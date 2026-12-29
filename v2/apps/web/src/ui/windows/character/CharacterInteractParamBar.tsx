/**
 * Parameter picker bar for all 8 parameterized `npc_interactions.json` verbs
 * (`about`, `gift`, `teach`, `help`, `trade_curio`, `wager`, `repay`, `trade` auto-nav)
 * (`RC16-8B-P1-13`).
 *
 * Includes proactive outbound natal item confirmation guard on `gift` and `trade_curio`,
 * while showing soul-bound items as disabled options with reason.
 *
 * Strictly zero raw `#hex` literals, zero `as any`, zero `three` imports.
 */

import { useEffect, useState } from "react";
import type { CharacterView, InventoryView, ItemCardDto } from "@ttd/bridge-types";
import { ERROR_NOTICE_STYLE, fetchWindowView, type UiLang } from "../../components/index.js";
import { UncontrolledTextInput } from "../../input/index.js";
import { trChar } from "./character_helpers.js";
import type { NpcInteractVerbEntry } from "./character_interact_catalog.js";

export interface CharacterInteractParamBarProps {
  readonly verb: NpcInteractVerbEntry;
  readonly target: CharacterView;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly natalConfirmItemId: string | null;
  readonly onSubmit: (note: string | null) => void;
  readonly onCancel: () => void;
}

export interface BuildInteractParamNoteArgs {
  readonly paramKind: NpcInteractVerbEntry["paramKind"];
  readonly defaultNote?: string | null;
  readonly ltAmount: string;
  readonly giftMode: "lt" | "item";
  readonly helpKind: "loan" | "guide" | "introduction";
  readonly lessonChoice: string;
  readonly targetPersonId: string;
  readonly obligationNote: string;
  readonly selectedItemId: string;
}

/** Detects whether an inventory item is a Natal treasure (`is_natal` or name/stat marker). */
export function isItemNatal(item: ItemCardDto | null | undefined): boolean {
  if (!item) return false;
  if (item.is_natal === true) return true;
  if (item.stat_labels.some((s) => s.toLowerCase().includes("natal"))) return true;
  return item.name.toLowerCase().includes("natal") || item.name.toLowerCase().includes("bản mệnh");
}

/** Builds the wire `note` parameter for parameterized NPC interaction verbs (`IC-W17-M2-04`). */
export function buildInteractParamNote({
  paramKind,
  defaultNote = null,
  ltAmount,
  giftMode,
  helpKind,
  lessonChoice,
  targetPersonId,
  obligationNote,
  selectedItemId,
}: BuildInteractParamNoteArgs): string | null {
  switch (paramKind) {
    case "person": {
      const clean = targetPersonId.trim();
      return clean.length > 0 ? clean : null;
    }
    case "gift":
      if (giftMode === "item") return selectedItemId.trim() || null;
      return String(Math.max(1, Math.floor(Number(ltAmount) || 10)));
    case "lesson":
      return lessonChoice.trim() || "insight";
    case "help":
      if (helpKind === "loan") {
        const amt = Math.floor(Number(ltAmount) || 0);
        return amt > 0 ? String(amt) : "loan";
      }
      return helpKind;
    case "curio":
      return selectedItemId.trim() || null;
    case "wager":
      return String(Math.max(1, Math.floor(Number(ltAmount) || 50)));
    case "obligation": {
      const clean = obligationNote.trim();
      return clean.length > 0 ? clean : null;
    }
    default:
      return defaultNote ?? null;
  }
}

/** Inline parameter selector for parameterized NPC interaction verbs. */
export function CharacterInteractParamBar({
  verb,
  target,
  lang,
  busy,
  natalConfirmItemId,
  onSubmit,
  onCancel,
}: CharacterInteractParamBarProps) {
  const [ltAmount, setLtAmount] = useState(verb.id === "wager" ? "50" : "10");
  const [giftMode, setGiftMode] = useState<"lt" | "item">("lt");
  const [helpKind, setHelpKind] = useState<"loan" | "guide" | "introduction">("loan");
  const [lessonChoice, setLessonChoice] = useState("insight");
  const [targetPersonId, setTargetPersonId] = useState(target.ties[0]?.target_id ?? "");
  const [obligationNote, setObligationNote] = useState("");
  const [selectedItemId, setSelectedItemId] = useState("");
  const [natalGiftConfirmed, setNatalGiftConfirmed] = useState(false);
  const [invItems, setInvItems] = useState<readonly ItemCardDto[]>([]);
  const [invLoading, setInvLoading] = useState(false);

  const needsInv = verb.paramKind === "gift" || verb.paramKind === "curio";
  useEffect(() => {
    if (!needsInv) return undefined;
    const controller = new AbortController();
    setInvLoading(true);
    void fetchWindowView<Extract<import("@ttd/bridge-types").WireReply, { readonly kind: "inventory" }>>(
      { kind: "inventory", filter: null, category: null, offset: 0, limit: 200 },
      undefined,
      controller.signal,
    )
      .then((reply: InventoryView & { readonly kind: "inventory" }) => {
        if (controller.signal.aborted) return;
        const usable = reply.items.filter(
          (it) =>
            it.qty > 0 &&
            !it.equipped &&
            !it.reserved &&
            !it.consigned &&
            !it.lost &&
            !it.planted,
        );
        const filtered =
          verb.paramKind === "curio"
            ? usable.filter((it) => it.rarity >= 2)
            : usable;
        setInvItems(filtered);
        const firstEligible = filtered.find((it) => !it.bound);
        setSelectedItemId((prev) =>
          prev.length > 0 && filtered.some((it) => it.id === prev && !it.bound)
            ? prev
            : (firstEligible?.id ?? ""),
        );
      })
      .catch(() => {
        if (!controller.signal.aborted) setInvItems([]);
      })
      .finally(() => {
        if (!controller.signal.aborted) setInvLoading(false);
      });
    return () => controller.abort();
  }, [lang, needsInv, verb.paramKind]);

  useEffect(() => {
    setNatalGiftConfirmed(false);
  }, [selectedItemId, giftMode]);

  const selectedItem = invItems.find((it) => it.id === selectedItemId) ?? null;
  const selectedIsNatal =
    ((verb.paramKind === "gift" && giftMode === "item") || verb.paramKind === "curio") &&
    isItemNatal(selectedItem);

  const teachableManuals = (() => {
    const seen = new Set<string>();
    const out: Array<{ readonly id: string; readonly name: string }> = [];
    for (const row of [...target.known_manuals, ...target.cong_phap]) {
      const tid = (row.tech_id ?? "").trim();
      if (tid.length === 0 || seen.has(tid)) continue;
      seen.add(tid);
      out.push({ id: tid, name: row.name.trim() || tid });
    }
    return out;
  })();

  const buildNote = (): string | null => {
    const base = buildInteractParamNote({
      paramKind: verb.paramKind,
      defaultNote: verb.defaultNote ?? null,
      ltAmount,
      giftMode,
      helpKind,
      lessonChoice,
      targetPersonId,
      obligationNote,
      selectedItemId,
    });
    if (selectedIsNatal && natalGiftConfirmed && base !== null && !base.startsWith("confirm:")) {
      return verb.paramKind === "curio" ? `confirm:${base}` : base;
    }
    return base;
  };

  const canSubmit = (): boolean => {
    if (selectedIsNatal && !natalGiftConfirmed) return false;
    if (verb.paramKind === "curio") return selectedItemId.trim().length > 0 && !(selectedItem?.bound ?? false);
    if (verb.paramKind === "gift" && giftMode === "item") {
      return selectedItemId.trim().length > 0 && !(selectedItem?.bound ?? false);
    }
    if (verb.paramKind === "person") return targetPersonId.trim().length > 0;
    return true;
  };

  const label = trChar(lang, verb.en, verb.vi, verb.zh);

  return (
    <div
      data-testid={`interact-param-bar-${verb.id}`}
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 6,
        padding: "7px 8px",
        borderRadius: 3,
        border: "1px solid var(--ttd-brass-bright)",
        backgroundColor: "var(--ttd-parchment-card)",
        fontSize: "var(--ttd-text-xs)",
      }}
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
        <strong>{label}</strong>
        <button type="button" className="ttd-btn ttd-btn-compact" onClick={onCancel}>
          {trChar(lang, "Cancel", "Hủy", "取消")}
        </button>
      </div>

      {verb.paramKind === "help" && (
        <div style={{ display: "flex", flexWrap: "wrap", gap: 6, alignItems: "center" }}>
          <select
            className="ttd-input"
            value={helpKind}
            data-testid="select-interact-help-kind"
            onChange={(ev) => setHelpKind(ev.currentTarget.value as "loan" | "guide" | "introduction")}
          >
            <option value="loan">{trChar(lang, "Loan (LT)", "Vay Linh Thạch", "借款")}</option>
            <option value="guide">{trChar(lang, "Guide to Place", "Dẫn đường", "引路")}</option>
            <option value="introduction">{trChar(lang, "Sect Introduction", "Tiến cử Tông môn", "宗门引荐")}</option>
          </select>
          {helpKind === "loan" && (
            <input
              type="number"
              min={0}
              className="ttd-input"
              style={{ width: 90 }}
              value={ltAmount}
              data-testid="input-interact-help-amount"
              placeholder={trChar(lang, "Default LT", "LT mặc định", "默认灵石")}
              onChange={(ev) => setLtAmount(ev.currentTarget.value)}
            />
          )}
        </div>
      )}

      {verb.paramKind === "lesson" && (
        <select
          className="ttd-input"
          value={lessonChoice}
          data-testid="select-interact-lesson"
          onChange={(ev) => setLessonChoice(ev.currentTarget.value)}
        >
          <option value="insight">{trChar(lang, "General Insight", "Khải ngộ chung", "一般指点")}</option>
          {teachableManuals.map((m) => (
            <option key={m.id} value={`manual:${m.id}`}>
              {trChar(lang, `Manual: ${m.name}`, `Bí tịch: ${m.name}`, `功法：${m.name}`)}
            </option>
          ))}
        </select>
      )}

      {verb.paramKind === "gift" && (
        <div style={{ display: "flex", flexWrap: "wrap", gap: 6, alignItems: "center" }}>
          <select
            className="ttd-input"
            value={giftMode}
            data-testid="select-interact-gift-mode"
            onChange={(ev) => setGiftMode(ev.currentTarget.value as "lt" | "item")}
          >
            <option value="lt">{trChar(lang, "Spirit Stones (LT)", "Linh Thạch", "灵石")}</option>
            <option value="item">{trChar(lang, "Inventory Item", "Vật phẩm", "背包物品")}</option>
          </select>
          {giftMode === "lt" ? (
            <input
              type="number"
              min={1}
              className="ttd-input"
              style={{ width: 90 }}
              value={ltAmount}
              data-testid="input-interact-gift-lt"
              onChange={(ev) => setLtAmount(ev.currentTarget.value)}
            />
          ) : (
            <select
              className="ttd-input"
              value={selectedItemId}
              disabled={invLoading || invItems.length === 0}
              data-testid="select-interact-gift-item"
              onChange={(ev) => setSelectedItemId(ev.currentTarget.value)}
            >
              {invItems.length === 0 && (
                <option value="">{invLoading ? "..." : trChar(lang, "No giftable items", "Không có vật phẩm", "无可用物品")}</option>
              )}
              {invItems.map((it) => (
                <option key={it.id} value={it.id} disabled={it.bound}>
                  {it.name} ×{Math.max(1, Math.round(it.qty))}
                  {it.bound ? ` — ${trChar(lang, "Bound", "Đã khóa hồn", "已绑定")}` : ""}
                  {isItemNatal(it) ? ` [${trChar(lang, "Natal", "Bản Mệnh", "本命")}]` : ""}
                </option>
              ))}
            </select>
          )}
        </div>
      )}

      {verb.paramKind === "curio" && (
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          <select
            className="ttd-input"
            value={selectedItemId}
            disabled={invLoading || invItems.length === 0}
            data-testid="select-interact-curio-item"
            onChange={(ev) => setSelectedItemId(ev.currentTarget.value)}
          >
            {invItems.length === 0 && (
              <option value="">{invLoading ? "..." : trChar(lang, "No curios (rarity >= 2)", "Không có kỳ vật (phẩm >= 2)", "无奇物（稀有度>=2）")}</option>
            )}
            {invItems.map((it) => (
              <option key={it.id} value={it.id} disabled={it.bound}>
                {it.name} (R{it.rarity})
                {it.bound ? ` — ${trChar(lang, "Bound", "Đã khóa hồn", "已绑定")}` : ""}
                {isItemNatal(it) ? ` [${trChar(lang, "Natal", "Bản Mệnh", "本命")}]` : ""}
              </option>
            ))}
          </select>
          {natalConfirmItemId !== null && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={busy}
              data-testid="btn-interact-curio-confirm-natal"
              onClick={() => onSubmit(`confirm:${natalConfirmItemId}`)}
            >
              {trChar(
                lang,
                `Confirm Natal Curio (${natalConfirmItemId})`,
                `Xác nhận Bản Mệnh (${natalConfirmItemId})`,
                `确认献出本命奇物 (${natalConfirmItemId})`,
              )}
            </button>
          )}
        </div>
      )}

      {selectedIsNatal && (
        <div style={ERROR_NOTICE_STYLE} data-testid="interact-natal-guard-warning">
          <div style={{ fontWeight: 700, marginBottom: 4 }}>
            {trChar(
              lang,
              "Natal Treasure Warning: gifting or trading away your Natal weapon severs its nurture bond!",
              "Cảnh báo Bản Mệnh Pháp Bảo: tặng hoặc đổi sẽ cắt đứt liên kết bản mệnh!",
              "本命法宝警告：赠出或交易本命法宝将斩断温养羁绊！",
            )}
          </div>
          <label style={{ display: "inline-flex", alignItems: "center", gap: 5, cursor: "pointer" }}>
            <input
              type="checkbox"
              checked={natalGiftConfirmed}
              data-testid="chk-interact-confirm-natal"
              onChange={(ev) => setNatalGiftConfirmed(ev.currentTarget.checked)}
            />
            <span>{trChar(lang, "I understand — sever Natal bond", "Tôi hiểu — chấp nhận cắt Bản Mệnh", "我已了解 — 确认斩断本命")}</span>
          </label>
        </div>
      )}

      {verb.paramKind === "person" && (
        <div style={{ display: "flex", flexWrap: "wrap", gap: 6, alignItems: "center" }}>
          {target.ties.length > 0 && (
            <select
              className="ttd-input"
              value={target.ties.some((t) => t.target_id === targetPersonId) ? targetPersonId : ""}
              data-testid="select-interact-about-person"
              onChange={(ev) => setTargetPersonId(ev.currentTarget.value)}
            >
              <option value="">{trChar(lang, "-- pick tie --", "-- chọn nhân duyên --", "-- 选择关系人 --")}</option>
              {target.ties.map((t) => (
                <option key={t.target_id} value={t.target_id}>{t.target_name} ({t.target_id})</option>
              ))}
            </select>
          )}
          <UncontrolledTextInput
            className="ttd-input"
            style={{ width: 110 }}
            syncValue={targetPersonId}
            placeholder="p5267"
            data-testid="input-interact-about-person"
            onRawInput={setTargetPersonId}
          />
        </div>
      )}

      {verb.paramKind === "wager" && (
        <input
          type="number"
          min={1}
          className="ttd-input"
          style={{ width: 100 }}
          value={ltAmount}
          data-testid="input-interact-wager-lt"
          onChange={(ev) => setLtAmount(ev.currentTarget.value)}
        />
      )}

      {verb.paramKind === "obligation" && (
        <UncontrolledTextInput
          className="ttd-input"
          syncValue={obligationNote}
          placeholder={trChar(lang, "Obligation key (optional)", "Mã ân nghĩa (tùy chọn)", "人情编号（可选）")}
          data-testid="input-interact-obligation"
          onRawInput={setObligationNote}
        />
      )}

      <div style={{ display: "flex", justifyContent: "flex-end", gap: 6 }}>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          disabled={busy || !canSubmit()}
          data-testid={`btn-interact-param-submit-${verb.id}`}
          onClick={() => onSubmit(buildNote())}
        >
          {busy ? "..." : trChar(lang, `Send ${label}`, `Gửi ${label}`, `执行${label}`)}
        </button>
      </div>
    </div>
  );
}
