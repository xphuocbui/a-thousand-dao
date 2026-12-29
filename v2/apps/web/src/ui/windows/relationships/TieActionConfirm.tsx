/**
 * Inline confirmation for tie actions that spend stones or risk injury.
 * Cancel comes first and takes focus, so a stray Enter never commits. Escape goes through the shared
 * sub-modal stack, so an open tooltip closes first and the window behind stays open.
 */

import { useEffect, useRef } from "react";
import { formatLt, uiText, type UiLang } from "../../components/index.js";
import { useModalEscLayer } from "../../overlays/modal_focus.js";

export type ConfirmedTieVerb = "gift" | "spar";

/** Stones handed over when a gift is sent without choosing an amount or item. */
export const DEFAULT_GIFT_LT = 10;

export function tieConfirmPrompt(verb: ConfirmedTieVerb, name: string, lang: UiLang): string {
  return verb === "gift"
    ? uiText(lang, `Give ${name} ${formatLt(DEFAULT_GIFT_LT)}?`, `Tặng ${name} ${formatLt(DEFAULT_GIFT_LT)}?`, `赠予 ${name} ${formatLt(DEFAULT_GIFT_LT)}？`)
    : uiText(lang, `Spar with ${name}? It takes a tenth of the season and the loser is hurt.`, `Luận bàn với ${name}? Tốn một phần mười mùa, bên thua bị thương.`, `与 ${name} 切磋？耗费十分之一季，败者受伤。`);
}

export interface TieActionConfirmProps {
  readonly verb: ConfirmedTieVerb;
  readonly targetId: string;
  readonly targetName: string;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onCancel: () => void;
  readonly onConfirm: () => void;
}

export function TieActionConfirm({ verb, targetId, targetName, lang, busy, onCancel, onConfirm }: TieActionConfirmProps) {
  const cancelRef = useRef<HTMLButtonElement | null>(null);
  useEffect(() => {
    cancelRef.current?.focus();
  }, [verb]);
  useModalEscLayer(() => {
    if (!busy) onCancel();
  }, true);
  const prompt = tieConfirmPrompt(verb, targetName, lang);
  return (
    <div
      role="alertdialog"
      aria-label={prompt}
      data-testid={`tie-confirm-${targetId}`}
      data-verb={verb}
      style={{
        display: "flex", flexWrap: "wrap", alignItems: "center", justifyContent: "flex-end", gap: 6, padding: "4px 7px",
        borderRadius: 2, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-odds-mid-bg)",
        color: "var(--ttd-odds-mid-fg)", fontSize: "var(--ttd-text-xs)", fontWeight: 600,
      }}
    >
      <span style={{ flex: "1 1 160px", minWidth: 0 }}>{prompt}</span>
      <button ref={cancelRef} type="button" className="ttd-wood-btn" disabled={busy} data-testid={`btn-tie-confirm-cancel-${targetId}`} onClick={onCancel}>
        {uiText(lang, "Cancel", "Hủy", "取消")}
      </button>
      <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy} data-testid={`btn-tie-confirm-ok-${targetId}`} onClick={onConfirm}>
        {verb === "gift" ? uiText(lang, "Give", "Tặng", "赠送") : uiText(lang, "Spar", "Luận bàn", "切磋")}
      </button>
    </div>
  );
}
