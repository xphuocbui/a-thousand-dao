/**
 * Mortal-mode C5 NPC Quick-Action Bar (`Talk` / `Gift` / `Pin` / `Travel` / `Open Interact`)
 * rendered on NPC sheets in `character/route.tsx` (`T-081`).
 *
 * Strictly suppressed on player sheets and in Observer mode. Every button maintains a `>= 32px`
 * hit target and wraps disabled buttons in non-disabled tooltip `<span>`s (`W22-WEB-P1-06`).
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, pure LF.
 */

import { useEffect, useRef, useState, type CSSProperties } from "react";
import type { CharacterView, FrontendBlock } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatUserCommandError,
  humanizeSlug,
  useWindowQuery,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { useSimSession } from "../../hud/world_session_types.js";
import { toggleFrontendPin } from "../../shell/app_shell_helpers.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { trChar, type CharacterTabId } from "./character_helpers.js";

export interface CharacterNpcActionBarProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
  readonly effectiveTab: CharacterTabId;
  readonly locked?: boolean;
  readonly onOpenInteract: () => void;
}

const BAR_STYLE: CSSProperties = {
  display: "flex",
  flexWrap: "wrap",
  alignItems: "center",
  gap: 6,
  padding: "4px 6px",
  borderRadius: 2,
  border: "1px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-parchment-card)",
};

const ACTION_BTN_STYLE: CSSProperties = {
  minHeight: 32,
  padding: "4px 10px",
  display: "inline-flex",
  alignItems: "center",
  gap: 5,
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
};

export interface NpcQuickActionGuards {
  readonly talkVerbId: "greet" | "chat";
  readonly talkDisabledReason: string | null;
  readonly giftDisabledReason: string | null;
  readonly travelDisabledReason: string | null;
}

/** Evaluates Talk / Gift / Travel disable reasons including `data.interact === null` (`RC-W5B3A-05`). */
export function resolveNpcQuickActionGuards(data: CharacterView, lang: UiLang): NpcQuickActionGuards {
  const interact = data.interact ?? null;
  const talkVerbId: "greet" | "chat" = interact?.met === false ? "greet" : "chat";
  const talkVerb = interact?.verbs.find((v) => v.id === talkVerbId) ?? null;
  const giftVerb = interact?.verbs.find((v) => v.id === "gift") ?? null;
  const unavailableReason = trChar(
    lang,
    "Direct interaction is unavailable for this subject.",
    "Không thể tương tác trực tiếp với đối tượng này.",
    "无法与此对象直接交互。",
  );

  const talkDisabledReason = !data.alive
    ? trChar(lang, "This cultivator has passed away.", "Vị đạo hữu này đã quy tiên.", "此修已陨落。")
    : interact === null
      ? unavailableReason
      : !interact.here
        ? trChar(lang, "Travel to their location first.", "Cần đến cùng vị trí trước.", "需先前往其所在之地。")
        : talkVerb !== null && !talkVerb.enabled
          ? humanizeSlug(talkVerb.disabled_reason ?? "unavailable")
          : null;

  const giftDisabledReason = !data.alive
    ? trChar(lang, "This cultivator has passed away.", "Vị đạo hữu này đã quy tiên.", "此修已陨落。")
    : interact === null
      ? unavailableReason
      : !interact.here
        ? trChar(lang, "Must be at the same location to gift.", "Phải ở cùng nơi mới có thể tặng lễ.", "须在同一地点方可赠礼。")
        : giftVerb !== null && !giftVerb.enabled
          ? humanizeSlug(giftVerb.disabled_reason ?? "unavailable")
          : null;

  const travelDisabledReason = !data.alive
    ? trChar(lang, "This cultivator has passed away.", "Vị đạo hữu này đã quy tiên.", "此修已陨落。")
    : data.location_id === null || data.location_id.trim().length === 0
      ? trChar(lang, "Location unknown.", "Chưa rõ vị trí.", "行踪不明。")
      : interact !== null && interact.here
        ? trChar(lang, "You are already at their location.", "Bạn đang ở cùng vị trí với họ.", "你已与其身处同地。")
        : null;

  return { talkVerbId, talkDisabledReason, giftDisabledReason, travelDisabledReason };
}

/** Renders the Mortal C5 quick-action strip for living or fallen NPC sheets (`T-081`). */
export function CharacterNpcActionBar({
  data,
  lang,
  effectiveTab,
  locked = false,
  onOpenInteract,
}: CharacterNpcActionBarProps) {
  const sim = useSimSession();
  const [busyAction, setBusyAction] = useState<string | null>(null);
  const [actionStatus, setActionStatus] = useState<WindowCommandResult | null>(null);
  const activePersonRef = useRef(data.person_id);
  activePersonRef.current = data.person_id;
  const reqSeqRef = useRef(0);

  useEffect(() => {
    reqSeqRef.current += 1;
    setBusyAction(null);
    setActionStatus(null);
  }, [data.person_id]);

  const frontendQuery = useWindowQuery<{ readonly kind: "frontend_state"; readonly frontend: FrontendBlock }>(
    `char_c5_pins:${data.person_id}`,
    { kind: "frontend_state" },
    !data.is_player,
  );

  const pinned = (frontendQuery.data?.frontend.outliner_pins ?? []).includes(data.person_id);
  const interact = data.interact ?? null;
  const here = interact?.here ?? true;
  const { talkVerbId, talkDisabledReason, giftDisabledReason, travelDisabledReason } =
    resolveNpcQuickActionGuards(data, lang);

  const handleQuickTalk = async (): Promise<void> => {
    if (locked || busyAction !== null || talkDisabledReason !== null) return;
    const targetPersonId = data.person_id;
    const reqSeq = ++reqSeqRef.current;
    setBusyAction("talk");
    setActionStatus(null);
    const res = await dispatchWindowCommand({
      kind: "interact_npc",
      target_id: targetPersonId,
      verb: talkVerbId,
      note: null,
    });
    if (activePersonRef.current !== targetPersonId || reqSeq !== reqSeqRef.current) return;
    setBusyAction(null);
    setActionStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
  };

  const handleQuickGift = (): void => {
    if (locked || giftDisabledReason !== null) return;
    playUiCue("button_click");
    onOpenInteract();
  };

  const handleTogglePin = async (): Promise<void> => {
    if (locked || busyAction !== null) return;
    const current = frontendQuery.data?.frontend ?? null;
    if (current === null) return;
    const targetPersonId = data.person_id;
    const toggled = toggleFrontendPin(current, targetPersonId);
    if (toggled.capped) {
      setActionStatus({
        ok: false,
        message: trChar(lang, "Outliner pin limit reached (12 max).", "Đã đạt giới hạn ghim (tối đa 12).", "关注栏已达上限（最多 12 个）。"),
        errorCode: "pin_cap",
      });
      playUiCue("refusal");
      return;
    }
    const reqSeq = ++reqSeqRef.current;
    setBusyAction("pin");
    setActionStatus(null);
    const res = await dispatchWindowCommand({ kind: "update_frontend", frontend: toggled.next });
    if (activePersonRef.current !== targetPersonId || reqSeq !== reqSeqRef.current) return;
    setBusyAction(null);
    setActionStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
  };

  const handleTravel = (): void => {
    if (locked || travelDisabledReason !== null || data.location_id === null) return;
    playUiCue("button_click");
    sim.openOverlay("focus_comparison", data.location_id, {
      preselectId: "travel",
      targetPlaceId: data.location_id,
      targetPlaceName: data.location_name,
    });
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
      <div style={BAR_STYLE} data-testid="npc-c5-action-bar" role="toolbar" aria-label={trChar(lang, "NPC quick actions", "Thao tác nhanh NPC", "快捷交互栏")}>
        <span
          style={{ display: "inline-flex" }}
          {...createTooltipTriggerProps<HTMLSpanElement>({
            entityKey: `ui:char:c5:talk:${data.person_id}`,
            inlineFallback: buildInlineTooltip(
              `ui:char:c5:talk:${data.person_id}`,
              trChar(lang, "Quick Talk", "Trò chuyện nhanh", "快捷交谈"),
              talkDisabledReason ??
                trChar(
                  lang,
                  talkVerbId === "greet" ? "Introduce yourself to this cultivator." : "Hold a brief conversation.",
                  talkVerbId === "greet" ? "Chào hỏi làm quen với đạo hữu này." : "Trò chuyện ngắn với đạo hữu này.",
                  talkVerbId === "greet" ? "上前见礼结识此修。" : "与此修简短寒暄交谈。",
                ),
            ),
          })}
        >
          <button
            type="button"
            className="ttd-wood-btn"
            style={ACTION_BTN_STYLE}
            disabled={locked || busyAction !== null || talkDisabledReason !== null}
            data-testid="btn-npc-c5-talk"
            onClick={() => void handleQuickTalk()}
          >
            <img src="/assets/icons/ui/bubble_people.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
            {busyAction === "talk" ? "..." : trChar(lang, "Talk", "Trò chuyện", "交谈")}
          </button>
        </span>

        <span
          style={{ display: "inline-flex" }}
          {...createTooltipTriggerProps<HTMLSpanElement>({
            entityKey: `ui:char:c5:gift:${data.person_id}`,
            inlineFallback: buildInlineTooltip(
              `ui:char:c5:gift:${data.person_id}`,
              trChar(lang, "Give Gift", "Tặng lễ", "赠礼"),
              giftDisabledReason ??
                trChar(lang, "Open Interact to choose a gift item or Spirit Stones.", "Mở mục Tương tác để chọn vật phẩm hoặc Linh thạch tặng.", "打开交互页选择赠送物品或灵石。"),
            ),
          })}
        >
          <button
            type="button"
            className="ttd-wood-btn"
            style={ACTION_BTN_STYLE}
            disabled={locked || giftDisabledReason !== null}
            data-testid="btn-npc-c5-gift"
            onClick={handleQuickGift}
          >
            <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
            {trChar(lang, "Gift", "Tặng lễ", "赠礼")}
          </button>
        </span>

        <span
          style={{ display: "inline-flex" }}
          {...createTooltipTriggerProps<HTMLSpanElement>({
            entityKey: `ui:char:c5:pin:${data.person_id}`,
            inlineFallback: buildInlineTooltip(
              `ui:char:c5:pin:${data.person_id}`,
              pinned ? trChar(lang, "Unpin from Outliner", "Bỏ ghim Sổ ghi nhớ", "取消关注") : trChar(lang, "Pin to Outliner", "Ghim vào Sổ ghi nhớ", "关注到速览"),
              trChar(lang, "Track this cultivator in your Outliner panel.", "Theo dõi tu sĩ này trong Sổ ghi nhớ.", "在右侧速览栏追踪此修士动态。"),
            ),
          })}
        >
          <button
            type="button"
            className={pinned ? "ttd-btn ttd-btn-compact ttd-btn-active" : "ttd-wood-btn"}
            style={ACTION_BTN_STYLE}
            disabled={locked || busyAction !== null || frontendQuery.data === null}
            aria-pressed={pinned}
            data-testid="btn-npc-c5-pin"
            onClick={() => void handleTogglePin()}
          >
            <img src="/assets/icons/ui/status_star.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
            {pinned ? trChar(lang, "Pinned", "Đã ghim", "已关注") : trChar(lang, "Pin", "Ghim", "关注")}
          </button>
        </span>

        <span
          style={{ display: "inline-flex" }}
          {...createTooltipTriggerProps<HTMLSpanElement>({
            entityKey: `ui:char:c5:travel:${data.person_id}`,
            inlineFallback: buildInlineTooltip(
              `ui:char:c5:travel:${data.person_id}`,
              trChar(lang, "Travel to Location", "Di chuyển tới vị trí", "前往其处"),
              travelDisabledReason ??
                trChar(
                  lang,
                  `Plan travel to ${data.location_name ?? data.location_id ?? "location"}.`,
                  `Lên đường tới ${data.location_name ?? data.location_id ?? "vị trí này"}.`,
                  `规划前往 ${data.location_name ?? data.location_id ?? "该处"}。`,
                ),
            ),
          })}
        >
          <button
            type="button"
            className="ttd-wood-btn"
            style={ACTION_BTN_STYLE}
            disabled={locked || travelDisabledReason !== null}
            data-testid="btn-npc-c5-travel"
            onClick={handleTravel}
          >
            <img src="/assets/icons/ui/win_places.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
            {here && interact !== null
              ? trChar(lang, "Here", "Tại đây", "同地")
              : trChar(lang, "Travel", "Đi tới", "前往")}
          </button>
        </span>

        <button
          type="button"
          className={effectiveTab === "interact" ? "ttd-btn ttd-btn-compact ttd-btn-active" : "ttd-wood-btn"}
          style={ACTION_BTN_STYLE}
          aria-pressed={effectiveTab === "interact"}
          data-testid="btn-npc-c5-open-interact"
          onClick={() => {
            playUiCue("tab_switch");
            onOpenInteract();
          }}
        >
          <img src="/assets/icons/ui/win_relationships.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
          {trChar(lang, "Open Interact", "Mở Tương tác", "打开交互")}
        </button>
      </div>

      {actionStatus !== null && (
        <div
          style={actionStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={actionStatus.ok ? "status" : "alert"}
          data-testid="npc-c5-action-status"
        >
          {actionStatus.ok ? actionStatus.message : formatUserCommandError(actionStatus, lang)}
        </div>
      )}
    </div>
  );
}
