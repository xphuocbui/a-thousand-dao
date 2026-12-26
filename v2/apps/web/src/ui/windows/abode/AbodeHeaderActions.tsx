/**
 * Extracted hero header actions for `abode/route.tsx` (`RC508-P1-28`).
 *
 * Keeps `abode/route.tsx` comfortably under 600 LOC, uses `UncontrolledTextInput`
 * for wilderness tile coordinates, distinguishes Rent Residence vs Open/Upgrade
 * Cave Abode with an explicit warning before replacing an existing cave abode,
 * and resets `confirmTakeResidence` on any grade or place change.
 *
 * Strictly zero raw `#hex` literals, strictly typed.
 */

import { useEffect, useState } from "react";
import type { AbodeDetailView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  FILTER_ROW_STYLE,
  dispatchWindowCommand,
  formatNum,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";

import { evaluateAbodeActionFlags } from "./abode_logic.js";

export { evaluateAbodeActionFlags };

export interface AbodeHeaderActionsProps {
  readonly data: AbodeDetailView;
  readonly lang: UiLang;
  readonly subject: string | undefined;
  readonly busyOrLocked: boolean;
  readonly onSetStatus: (res: WindowCommandResult) => void;
  readonly onRefetch: () => void;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "harvest" | "abode_heal",
    sfxCue?: "sfx_field_plant" | "sfx_field_harvest",
  ) => Promise<void>;
}

/** Residence rental, cave-abode opening, upgrade, and ground-inspection actions. */
export function AbodeHeaderActions({
  data,
  lang,
  subject,
  busyOrLocked,
  onSetStatus,
  onRefetch,
  onRunAction,
}: AbodeHeaderActionsProps) {
  const { isRented, hasCaveAbode, canRaiseGrade, showClaimAndRent, showClaimAbode, showLeaveAbode } =
    evaluateAbodeActionFlags(data);

  const [residenceGrade, setResidenceGrade] = useState<number>(1);
  const [confirmTakeResidence, setConfirmTakeResidence] = useState<boolean>(false);
  const [openCaveTile, setOpenCaveTile] = useState<string>(() =>
    /^-?\d+,-?\d+$/.test((subject ?? "").trim()) ? (subject ?? "").trim() : "",
  );
  const [confirmOpenCave, setConfirmOpenCave] = useState<boolean>(false);
  const [confirmLeave, setConfirmLeave] = useState<boolean>(false);

  useEffect(() => {
    if (data.has_abode && data.abode_grade >= 1) {
      setResidenceGrade(Math.max(1, Math.min(5, Math.trunc(data.abode_grade))));
    } else if (!data.has_abode) {
      setResidenceGrade(1);
    }
  }, [data.abode_grade, data.has_abode]);

  // Reset armed confirmations whenever target place, grade, or ownership state changes.
  useEffect(() => {
    setConfirmTakeResidence(false);
    setConfirmLeave(false);
  }, [data.place_id, residenceGrade, data.has_abode, isRented]);

  useEffect(() => {
    const clean = (subject ?? "").trim();
    if (/^-?\d+,-?\d+$/.test(clean)) {
      setOpenCaveTile(clean);
      setConfirmOpenCave(false);
    }
  }, [subject]);

  const validTile = /^-?\d+,-?\d+$/.test(openCaveTile);

  return (
    <div style={FILTER_ROW_STYLE}>
      <select
        className="ttd-input"
        style={{ flex: "none", width: 90 }}
        value={residenceGrade}
        aria-label={uiText(lang, "Residence grade", "Bậc động phủ", "洞府阶位")}
        data-testid="abode-residence-grade"
        onChange={(ev) => {
          setResidenceGrade(Math.max(1, Math.min(5, Number(ev.target.value) || 1)));
          setConfirmTakeResidence(false);
        }}
      >
        {[1, 2, 3, 4, 5].map((g) => (
          <option key={g} value={g}>
            {uiText(lang, `Grade ${g}`, `Bậc ${g}`, `${g}阶`)}
          </option>
        ))}
      </select>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact ttd-btn-commit"
        disabled={busyOrLocked}
        data-testid="btn-abode-open"
        title={
          hasCaveAbode
            ? uiText(
                lang,
                "Warning: renting a settlement residence abandons your existing cave abode.",
                "Cảnh báo: thuê nhà tại phường thị sẽ rời bỏ động phủ hiện tại.",
                "警告：租住坊市居所将放弃现有洞府。",
              )
            : uiText(
                lang,
                "Rent or upgrade a settlement residence at your current location.",
                "Thuê hoặc nâng cấp cư xá tại địa điểm hiện tại.",
                "在当前城镇租住或升级洞府居所。",
              )
        }
        onClick={() => {
          if (data.has_abode && !confirmTakeResidence) {
            setConfirmTakeResidence(true);
            onSetStatus({
              ok: true,
              message: hasCaveAbode
                ? uiText(
                    lang,
                    `Warning: click again to confirm abandoning your cave abode (${data.place_name}) and renting a Grade ${residenceGrade} residence.`,
                    `Cảnh báo: nhấn lần nữa để rời động phủ (${data.place_name}) và thuê cư xá bậc ${residenceGrade}.`,
                    `警告：再次点击以确认放弃现有洞府（${data.place_name}）并租住${residenceGrade}阶居所。`,
                  )
                : uiText(
                    lang,
                    `Click again to confirm changing to a Grade ${residenceGrade} rented residence.`,
                    `Nhấn lần nữa để xác nhận chuyển sang cư xá bậc ${residenceGrade}.`,
                    `再次点击以确认切换至${residenceGrade}阶租住居所。`,
                  ),
              errorCode: null,
            });
            return;
          }
          setConfirmTakeResidence(false);
          void runActionSafe(onRunAction, () =>
            dispatchWindowCommand(
              data.has_abode
                ? {
                    kind: "abode_op",
                    op: "take_residence",
                    place_id: data.place_id,
                    work_id: null,
                    herb_id: null,
                    plot_index: null,
                    seasons: Math.max(1, Math.min(5, residenceGrade)),
                  }
                : {
                    kind: "craft_action",
                    action: "claim_abode",
                    recipe_id: data.place_id ?? "",
                    qty: 1,
                    target_item_id: null,
                  },
            ),
          );
        }}
      >
        {data.has_abode
          ? confirmTakeResidence
            ? uiText(lang, `Confirm G${residenceGrade}?`, `Xác Nhận B${residenceGrade}?`, `确认${residenceGrade}阶？`)
            : isRented
              ? uiText(lang, `Switch Rent (G${residenceGrade})`, `Đổi Thuê (B${residenceGrade})`, `切换租住（${residenceGrade}阶）`)
              : uiText(lang, `Rent Residence (G${residenceGrade})`, `Thuê Cư Xá (B${residenceGrade})`, `租住居所（${residenceGrade}阶）`)
          : uiText(lang, "Claim Abode", "Khai Động Phủ", "开辟洞府")}
      </button>

      {showClaimAbode && data.has_abode && (
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={busyOrLocked}
          data-testid="btn-abode-claim"
          title={uiText(
            lang,
            "Claim a cave abode at your current location.",
            "Khai phá động phủ tại địa điểm hiện tại.",
            "在当前地点开辟洞府。",
          )}
          onClick={() =>
            void runActionSafe(onRunAction, () =>
              dispatchWindowCommand({
                kind: "craft_action",
                action: "claim_abode",
                recipe_id: data.place_id ?? "",
                qty: 1,
                target_item_id: null,
              }),
            )
          }
        >
          {uiText(lang, "Claim Abode", "Khai Động Phủ", "开辟洞府")}
        </button>
      )}

      {showClaimAndRent && (
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={busyOrLocked}
          data-testid="btn-abode-rent"
          title={uiText(
            lang,
            "Rent a settlement residence at your current location.",
            "Thuê cư xá tại địa điểm hiện tại.",
            "在当前坊市租住居所。",
          )}
          onClick={() =>
            void runActionSafe(onRunAction, () =>
              dispatchWindowCommand({
                kind: "abode_op",
                op: "take_residence",
                place_id: data.place_id,
                work_id: null,
                herb_id: null,
                plot_index: null,
                seasons: Math.max(1, Math.min(5, residenceGrade)),
              }),
            )
          }
        >
          {uiText(lang, `Rent Residence (G${residenceGrade})`, `Thuê Cư Xá (B${residenceGrade})`, `租住居所（${residenceGrade}阶）`)}
        </button>
      )}

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        disabled={busyOrLocked || !canRaiseGrade}
        data-testid="btn-abode-raise"
        title={
          isRented
            ? uiText(
                lang,
                "Rented residences cannot raise grade — switch rent grade or claim a cave abode instead.",
                "Cư xá thuê không thể nâng bậc — hãy đổi bậc thuê hoặc khai động phủ.",
                "租住居所无法升阶，请切换租住阶位或开辟洞府。",
              )
            : undefined
        }
        onClick={() =>
          void onRunAction(
            () =>
              dispatchWindowCommand({
                kind: "craft_action",
                action: "raise_abode",
                recipe_id: data.place_id ?? "",
                qty: 1,
                target_item_id: null,
              }),
            "abode_heal",
          )
        }
      >
        {uiText(lang, "Raise Grade", "Nâng Bậc", "升阶")}
      </button>

      {showLeaveAbode && (
        <button
          type="button"
          className={`ttd-btn ttd-btn-compact ${confirmLeave ? "ttd-btn-commit" : ""}`}
          disabled={busyOrLocked}
          data-testid="btn-abode-leave"
          onClick={() => {
            if (!confirmLeave) {
              setConfirmLeave(true);
              onSetStatus({
                ok: true,
                message: uiText(
                  lang,
                  `Click again to confirm leaving ${data.place_name}.`,
                  `Nhấn lần nữa để xác nhận rời bỏ ${data.place_name}.`,
                  `再次点击以确认离开 ${data.place_name}。`,
                ),
                errorCode: null,
              });
              return;
            }
            setConfirmLeave(false);
            void onRunAction(
              () =>
                dispatchWindowCommand({
                  kind: "abode_op",
                  op: "leave_abode",
                  place_id: data.place_id,
                  work_id: null,
                  herb_id: null,
                  plot_index: null,
                  seasons: null,
                }),
            );
          }}
        >
          {confirmLeave
            ? uiText(lang, "Confirm Leave?", "Xác Nhận Rời?", "确认离开？")
            : uiText(lang, "Leave Abode", "Rời Động Phủ", "离开洞府")}
        </button>
      )}

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        disabled={busyOrLocked}
        data-testid="btn-abode-inspect"
        onClick={() => {
          playUiCue("button_click");
          setConfirmOpenCave(false);
          setConfirmTakeResidence(false);
          onRefetch();
          onSetStatus({
            ok: true,
            message: uiText(
              lang,
              `Inspected ${data.place_name} (Qi ${formatNum(data.qi_density, 2)}x, ${data.plots.length} plots).`,
              `Đã khảo sát ${data.place_name} (Linh khí ${formatNum(data.qi_density, 2)}x, ${data.plots.length} ô).`,
              `已勘察 ${data.place_name}（灵气 ${formatNum(data.qi_density, 2)}x，${data.plots.length} 块药田）。`,
            ),
            errorCode: null,
          });
        }}
      >
        {uiText(lang, "Inspect Grounds", "Khảo Sát", "勘察灵地")}
      </button>

      <UncontrolledTextInput
        key={subject ?? "manual-tile"}
        id="abode-open-tile-input"
        className="ttd-input"
        defaultValue={openCaveTile}
        placeholder="x,y"
        ariaLabel={uiText(lang, "Wilderness tile x,y", "Tọa độ hoang dã x,y", "荒野坐标 x,y")}
        debounceMs={80}
        onDebouncedChange={(raw) => {
          setOpenCaveTile(raw.trim());
          setConfirmOpenCave(false);
        }}
        onCommit={(raw) => {
          setOpenCaveTile(raw.trim());
          setConfirmOpenCave(false);
        }}
      />

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        disabled={busyOrLocked || !validTile}
        data-testid="btn-abode-op-open"
        title={uiText(
          lang,
          "Open a wilderness cave abode at x,y (replaces any existing cave abode).",
          "Nhập tọa độ ô hoang dã x,y (chi phí theo cảnh giới, thay thế động phủ cũ).",
          "在荒野坐标 x,y 开辟洞府（将替代现有洞府）。",
        )}
        onClick={() => {
          if (!confirmOpenCave) {
            setConfirmOpenCave(true);
            onSetStatus({
              ok: true,
              message: uiText(
                lang,
                `Click again to confirm opening a cave abode at ${openCaveTile}${hasCaveAbode ? " (abandons current cave abode)" : ""}.`,
                `Nhấn lần nữa để xác nhận mở động phủ tại ${openCaveTile}${hasCaveAbode ? " (rời động phủ hiện tại)" : ""}.`,
                `再次点击以确认在 ${openCaveTile} 开辟洞府${hasCaveAbode ? "（将放弃当前洞府）" : ""}。`,
              ),
              errorCode: null,
            });
            return;
          }
          setConfirmOpenCave(false);
          void onRunAction(
            () =>
              dispatchWindowCommand({
                kind: "abode_op",
                op: "open_abode",
                place_id: openCaveTile,
                work_id: null,
                herb_id: null,
                plot_index: null,
                seasons: null,
              }),
            "abode_heal",
          );
        }}
      >
        {confirmOpenCave
          ? uiText(lang, "Confirm Open?", "Xác Nhận Mở?", "确认开辟？")
          : uiText(lang, "Open Cave", "Mở Động Phủ", "开辟洞府")}
      </button>

      {data.has_abode && (
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={busyOrLocked}
          data-testid="btn-abode-rest-sleep"
          title={uiText(lang, "Toggle dormant work slot to lower abode upkeep.", "Đưa công trình vào trạng thái ngủ đông để giảm phí duy trì.", "将洞府建筑切入休眠以降低维护费用。")}
          onClick={() =>
            void onRunAction(
              () =>
                dispatchWindowCommand({
                  kind: "abode_op",
                  op: "abode_sleep",
                  place_id: data.place_id,
                  work_id: data.works.find((w) => w.built)?.work_id ?? null,
                  herb_id: null,
                  plot_index: null,
                  seasons: null,
                }),
              "abode_heal",
            )
          }
        >
          {uiText(lang, "Rest / Sleep", "Hưu Tức / Ngủ Đông", "休眠调息")}
        </button>
      )}

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        disabled={busyOrLocked}
        data-testid="btn-abode-scavenge-ruin"
        title={uiText(lang, "Scavenge an ancient abode or ruin at your current site.", "Tìm kiếm di tích hoặc cổ phủ tại địa điểm hiện tại.", "探索当前地点的古府遗迹。")}
        onClick={() =>
          void onRunAction(
            () =>
              dispatchWindowCommand({
                kind: "world_misc_op",
                op: "scavenge_ruin",
                target_id: data.place_id,
                aux_id: null,
                flag: null,
              }),
          )
        }
      >
        {uiText(lang, "Scavenge Ruin", "Khám Phá Di Tích", "搜寻遗迹")}
      </button>

      {data.has_abode && !isRented && (
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={busyOrLocked}
          data-testid="btn-abode-commission-gp"
          title={uiText(lang, "Commission a personal Great Project at your cave abode site.", "Khởi công Đại Công Trình cá nhân tại động phủ.", "在个人洞府发起大型奇观工程。")}
          onClick={() =>
            void onRunAction(
              () =>
                dispatchWindowCommand({
                  kind: "world_misc_op",
                  op: "commission_own_great_project",
                  target_id: data.place_id,
                  aux_id: "tu_linh_dai_tran",
                  flag: null,
                }),
              "abode_heal",
            )
          }
        >
          {uiText(lang, "Commission Great Project", "Khởi Công Đại Công Trình", "兴建个人奇观")}
        </button>
      )}
    </div>
  );
}

function runActionSafe(
  run: AbodeHeaderActionsProps["onRunAction"],
  fn: () => Promise<WindowCommandResult>,
): Promise<void> {
  return run(fn, "abode_heal");
}
