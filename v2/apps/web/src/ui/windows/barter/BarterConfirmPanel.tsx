/**
 * In-place Cancel-first confirmation dialog for `Commit Barter` (`barter_window.gd:2303-2355`).
 *
 * Lists given/received item names, boot summary, Offer vs Ask totals, manual `0.55×` resale
 * warning, `natal_treasure` bond-break warning, and `forbidden_leak` warning.
 * `[Cancel]` sits on the left and receives initial focus; `[Confirm Barter]` sits on the right.
 *
 * Strictly zero raw `#hex` literals.
 */

import { useEffect, useRef } from "react";
import { formatLt, uiText, type UiLang } from "../../components/index.js";
import type { BarterAppraisalWarning } from "./barter_appraisal.js";
import type { BarterBootDirection } from "./barter_helpers.js";

export interface BarterConfirmPanelProps {
  readonly giveNames: readonly string[];
  readonly takeNames: readonly string[];
  readonly receivingManual: boolean;
  readonly bootDirection: BarterBootDirection;
  readonly bootAmountLt: number;
  readonly offerTotalLt: number;
  readonly askTotalLt: number;
  readonly warnings: readonly BarterAppraisalWarning[];
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onCancel: () => void;
  readonly onConfirm: () => void;
}

/** Cancel-first in-place confirmation panel before dispatching `barter_commit`. */
export function BarterConfirmPanel({
  giveNames,
  takeNames,
  receivingManual,
  bootDirection,
  bootAmountLt,
  offerTotalLt,
  askTotalLt,
  warnings,
  busy,
  lang,
  onCancel,
  onConfirm,
}: BarterConfirmPanelProps) {
  const cancelBtnRef = useRef<HTMLButtonElement | null>(null);

  useEffect(() => {
    cancelBtnRef.current?.focus();
  }, []);

  const bootSummary =
    bootAmountLt <= 0
      ? uiText(lang, "No Spirit-Stone boot", "Không bù linh thạch", "无灵石差价")
      : bootDirection === "player"
        ? uiText(lang, `You add ${formatLt(bootAmountLt, lang)}`, `Bạn bù ${formatLt(bootAmountLt, lang)}`, `我方补 ${formatLt(bootAmountLt, lang)}`)
        : uiText(lang, `They add ${formatLt(bootAmountLt, lang)}`, `Họ bù ${formatLt(bootAmountLt, lang)}`, `对方补 ${formatLt(bootAmountLt, lang)}`);
  const hasNatal = warnings.includes("natal_treasure");
  const hasForbidden = warnings.includes("forbidden_leak");
  const nothingLabel = uiText(lang, "nothing", "không có", "无");

  return (
    <div
      role="alertdialog"
      aria-label={uiText(lang, "Confirm Barter", "Xác nhận trao đổi", "确认易物")}
      data-testid="barter-commit-confirm"
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 6,
        padding: "9px 11px",
        borderRadius: 2,
        border: "2px solid var(--ttd-delta-warn)",
        backgroundColor: "var(--ttd-parchment-well)",
        color: "var(--ttd-ink-dark)",
        fontSize: "var(--ttd-text-small)",
      }}
    >
      <strong style={{ color: "var(--ttd-delta-warn)", fontSize: "var(--ttd-text-body)" }}>
        {uiText(lang, "Confirm Barter Terms", "Xác Nhận Điều Khoản Trao Đổi", "确认易物条款")}
      </strong>

      <div data-testid="barter-confirm-summary" style={{ lineHeight: 1.45, fontVariantNumeric: "tabular-nums" }}>
        <strong>{uiText(lang, "Give:", "Đưa:", "给出：")}</strong>{" "}
        {giveNames.length > 0 ? giveNames.join(", ") : nothingLabel} ·{" "}
        <strong>{uiText(lang, "Receive:", "Nhận:", "获得：")}</strong>{" "}
        {takeNames.length > 0 ? takeNames.join(", ") : nothingLabel} · {bootSummary} ·{" "}
        <strong>
          {uiText(lang, "Offer", "Chào", "出价")} {formatLt(offerTotalLt, lang)}{" "}
          {uiText(lang, "vs Ask", "so Đòi", "对比")} {formatLt(askTotalLt, lang)}
        </strong>
      </div>

      {receivingManual && (
        <div data-testid="barter-confirm-manual-warning" style={{ color: "var(--ttd-delta-warn)", fontWeight: 700 }}>
          {uiText(
            lang,
            "[!] Manual resale cap: bartered manuals resell at max 0.55×.",
            "[!] Giới hạn bán lại công pháp: tối đa 0.55×.",
            "[!] 功法转售上限：最高按 0.55× 折价。",
          )}
        </div>
      )}

      {hasNatal && (
        <div data-testid="barter-confirm-natal-warning" style={{ color: "var(--ttd-delta-neg)", fontWeight: 700 }}>
          {uiText(
            lang,
            "Breaks unbound Natal Treasure bond permanently!",
            "Phá vỡ liên kết Bản Mệnh Pháp Bảo vĩnh viễn!",
            "将永久斩断本命法宝契约！",
          )}
        </div>
      )}

      {hasForbidden && (
        <div data-testid="barter-confirm-forbidden-warning" style={{ color: "var(--ttd-delta-neg)", fontWeight: 700 }}>
          {uiText(
            lang,
            "Outside-territory sect forbidden legacy — risks severe standing penalty!",
            "Truyền thừa cấm tông môn lọt ra ngoài — nguy cơ phạt nặng danh vọng!",
            "宗门禁传外泄——将面临严重声望惩罚！",
          )}
        </div>
      )}

      <div style={{ display: "flex", gap: 8, flexWrap: "wrap", paddingTop: 2 }}>
        <button
          ref={cancelBtnRef}
          type="button"
          className="ttd-wood-btn"
          disabled={busy}
          data-testid="btn-barter-commit-cancel"
          style={{ minHeight: 34 }}
          onClick={onCancel}
        >
          {uiText(lang, "Cancel", "Hủy", "取消")}
        </button>
        <button
          type="button"
          className="ttd-btn-gold"
          disabled={busy}
          data-testid="btn-barter-commit-confirm"
          style={{ minHeight: 34 }}
          onClick={onConfirm}
        >
          {uiText(lang, "Confirm Barter", "Xác Nhận Trao Đổi", "确认交换")}
        </button>
      </div>
    </div>
  );
}
