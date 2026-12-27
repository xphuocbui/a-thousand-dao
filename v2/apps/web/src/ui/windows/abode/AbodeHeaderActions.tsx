/**
 * Home Residence, Cave-Abode Ownership, Wilderness Tile, Scavenge & Great Project
 * Commission inset for Cave Abode (`abode/`).
 *
 * Relocated from the overcrowded top header ribbon into the left-column `Home` parchment
 * inset, preserving every `data-testid`, arm-confirm guard, and command payload.
 * Strictly zero raw `#hex` literals, strictly typed.
 */

import { useEffect, useState } from "react";
import type { AbodeDetailView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  FILTER_ROW_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  formatNum,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";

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

export const GREAT_PROJECT_KINDS = [
  { id: "tu_linh_dai_tran", en: "Great Gathering Array", vi: "Tụ Linh Đại Trận", zh: "聚灵大阵" },
  { id: "linh_mach_cu", en: "Vein Canal", vi: "Linh Mạch Cừ", zh: "灵脉渠" },
  { id: "linh_dien", en: "Spirit Field Terraces", vi: "Linh Điền", zh: "灵田阶地" },
  { id: "thien_the", en: "Cloud Ladder", vi: "Thiên Thê", zh: "天梯" },
  { id: "thuong_hoi_quan", en: "Trade Quarter", vi: "Thương Hội Quán", zh: "商会馆" },
  { id: "hai_de", en: "Harbour Works", vi: "Hải Đê", zh: "海堤" },
  { id: "ho_thanh_dai_tran", en: "Warding Wall", vi: "Hộ Thành Đại Trận", zh: "护城大阵" },
  { id: "tang_kinh_cac", en: "Scripture Pavilion", vi: "Tàng Kinh Các", zh: "藏经阁" },
  { id: "dan_lo", en: "Great Furnace", vi: "Đan Lô", zh: "丹炉" },
  { id: "tinh_that", en: "Sanctuary", vi: "Tĩnh Thất", zh: "静室" },
] as const;

/** Residence rental, cave-abode opening, upgrade, and ground-inspection Home inset. */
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

  const [selectedGpKind, setSelectedGpKind] = useState<string>(GREAT_PROJECT_KINDS[0].id);
  const canCommissionGp = data.abode_grade >= 4 && data.qi_density >= 1.5;
  const validTile = /^-?\d+,-?\d+$/.test(openCaveTile);
  const tipSpan = (entityKey: string, title: string, body: string) =>
    createTooltipTriggerProps<HTMLSpanElement>({
      entityKey,
      inlineFallback: buildInlineTooltip(entityKey, title, body),
    });

  return (
    <section id="abode-sec-home" className="ttd-abode-inset" data-testid="abode-home-section">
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
          {uiText(lang, "Home · Residence & Grounds", "Động Phủ · Cư Xá & Địa Thế", "洞府居所与地势")}
        </span>
        <span style={SUBTLE_LABEL_STYLE}>
          {data.has_abode
            ? isRented
              ? uiText(lang, `Rented G${data.abode_grade}`, `Thuê B${data.abode_grade}`, `租住 ${data.abode_grade}阶`)
              : uiText(lang, `Cave G${data.abode_grade}`, `Động Phủ B${data.abode_grade}`, `洞府 ${data.abode_grade}阶`)
            : uiText(lang, "Unclaimed", "Chưa khai phủ", "未开辟")}
        </span>
      </h3>
      <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />

      <div style={FILTER_ROW_STYLE}>
        <select
          className="ttd-input"
          style={{ flex: "none", width: 92 }}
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

        <span
          style={{ display: "inline-flex" }}
          {...tipSpan(
            "ui:abode:btn:open",
            uiText(lang, "Residence Tenure", "Cư Xá / Động Phủ", "居所权属"),
            hasCaveAbode
              ? uiText(lang, "Warning: renting a settlement residence abandons your existing cave abode.", "Cảnh báo: thuê nhà tại phường thị sẽ rời bỏ động phủ hiện tại.", "警告：租住坊市居所将放弃现有洞府。")
              : uiText(lang, "Rent or upgrade a settlement residence at your current location.", "Thuê hoặc nâng cấp cư xá tại địa điểm hiện tại.", "在当前城镇租住或升级洞府居所。"),
          )}
        >
          <button
            type="button"
            className={confirmTakeResidence || !data.has_abode ? "ttd-btn ttd-btn-compact ttd-btn-commit" : "ttd-wood-btn"}
            disabled={busyOrLocked}
            data-testid="btn-abode-open"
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
        </span>

        {showClaimAbode && data.has_abode && (
          <span
            style={{ display: "inline-flex" }}
            {...tipSpan(
              "ui:abode:btn:claim",
              uiText(lang, "Claim Abode", "Khai Động Phủ", "开辟洞府"),
              uiText(lang, "Claim a cave abode at your current location.", "Khai phá động phủ tại địa điểm hiện tại.", "在当前地点开辟洞府。"),
            )}
          >
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={busyOrLocked}
              data-testid="btn-abode-claim"
              onClick={() =>
                void runActionSafe(onRunAction, () =>
                  dispatchWindowCommand({ kind: "craft_action", action: "claim_abode", recipe_id: data.place_id ?? "", qty: 1, target_item_id: null }),
                )
              }
            >
              {uiText(lang, "Claim Abode", "Khai Động Phủ", "开辟洞府")}
            </button>
          </span>
        )}

        {showClaimAndRent && (
          <span
            style={{ display: "inline-flex" }}
            {...tipSpan(
              "ui:abode:btn:rent",
              uiText(lang, "Rent Residence", "Thuê Cư Xá", "租住居所"),
              uiText(lang, "Rent a settlement residence at your current location.", "Thuê cư xá tại địa điểm hiện tại.", "在当前坊市租住居所。"),
            )}
          >
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={busyOrLocked}
              data-testid="btn-abode-rent"
              onClick={() =>
                void runActionSafe(onRunAction, () =>
                  dispatchWindowCommand({ kind: "abode_op", op: "take_residence", place_id: data.place_id, work_id: null, herb_id: null, plot_index: null, seasons: Math.max(1, Math.min(5, residenceGrade)) }),
                )
              }
            >
              {uiText(lang, `Rent Residence (G${residenceGrade})`, `Thuê Cư Xá (B${residenceGrade})`, `租住居所（${residenceGrade}阶）`)}
            </button>
          </span>
        )}

        <span
          style={{ display: "inline-flex" }}
          {...tipSpan(
            "ui:abode:btn:raise",
            uiText(lang, "Raise Grade", "Nâng Bậc", "升阶"),
            isRented
              ? uiText(lang, "Rented residences cannot raise grade — switch rent grade or claim a cave abode instead.", "Cư xá thuê không thể nâng bậc — hãy đổi bậc thuê hoặc khai động phủ.", "租住居所无法升阶，请切换租住阶位或开辟洞府。")
              : uiText(lang, "Upgrade your cave abode to unlock additional work slots and Spirit Field plots.", "Nâng bậc động phủ để mở thêm ô công trình và linh điền.", "提升洞府阶位以解锁更多建筑槽位与灵田。"),
          )}
        >
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={busyOrLocked || !canRaiseGrade}
            data-testid="btn-abode-raise"
            onClick={() =>
              void onRunAction(
                () => dispatchWindowCommand({ kind: "craft_action", action: "raise_abode", recipe_id: data.place_id ?? "", qty: 1, target_item_id: null }),
                "abode_heal",
              )
            }
          >
            {uiText(lang, "Raise Grade", "Nâng Bậc", "升阶")}
          </button>
        </span>

        {showLeaveAbode && (
          <button
            type="button"
            className={confirmLeave ? "ttd-btn ttd-btn-compact ttd-btn-commit" : "ttd-wood-btn"}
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
          className="ttd-wood-btn"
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
      </div>

      <div
        style={{
          ...FILTER_ROW_STYLE,
          paddingTop: 6,
          borderTop: "1px solid var(--ttd-parchment-border)",
        }}
      >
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

        <span
          style={{ display: "inline-flex" }}
          {...tipSpan(
            "ui:abode:btn:open-tile",
            uiText(lang, "Open Wilderness Cave", "Mở Động Phủ Hoang Dã", "开辟荒野洞府"),
            uiText(lang, "Enter tile coordinates x,y (supports 0 and negative values). Replaces any existing cave abode.", "Nhập tọa độ ô hoang dã x,y (hỗ trợ 0 và số âm). Thay thế động phủ cũ.", "输入荒野坐标 x,y（支持0与负数），将替代现有洞府。"),
          )}
        >
          <button
            type="button"
            className={confirmOpenCave ? "ttd-btn ttd-btn-compact ttd-btn-commit" : "ttd-wood-btn"}
            disabled={busyOrLocked || !validTile}
            data-testid="btn-abode-op-open"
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
                () => dispatchWindowCommand({ kind: "abode_op", op: "open_abode", place_id: openCaveTile, work_id: null, herb_id: null, plot_index: null, seasons: null }),
                "abode_heal",
              );
            }}
          >
            {confirmOpenCave
              ? uiText(lang, "Confirm Open?", "Xác Nhận Mở?", "确认开辟？")
              : uiText(lang, "Open Cave", "Mở Động Phủ", "开辟洞府")}
          </button>
        </span>

        <span
          style={{ display: "inline-flex" }}
          {...tipSpan(
            "ui:abode:btn:scavenge",
            uiText(lang, "Scavenge Ruin", "Khám Phá Di Tích", "搜寻遗迹"),
            uiText(lang, "Scavenge an ancient abode or ruin at your current site.", "Tìm kiếm di tích hoặc cổ phủ tại địa điểm hiện tại.", "探索当前地点的古府遗迹。"),
          )}
        >
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={busyOrLocked}
            data-testid="btn-abode-scavenge-ruin"
            onClick={() =>
              void onRunAction(
                () => dispatchWindowCommand({ kind: "world_misc_op", op: "scavenge_ruin", target_id: data.place_id, aux_id: null, flag: null }),
              )
            }
          >
            {uiText(lang, "Scavenge Ruin", "Khám Phá Di Tích", "搜寻遗迹")}
          </button>
        </span>
      </div>

      {data.has_abode && !isRented && (
        <div
          style={{
            ...FILTER_ROW_STYLE,
            paddingTop: 6,
            borderTop: "1px solid var(--ttd-parchment-border)",
          }}
        >
          <select
            className="ttd-input"
            style={{ flex: 1, minWidth: 150 }}
            value={selectedGpKind}
            disabled={busyOrLocked || !canCommissionGp}
            aria-label={uiText(lang, "Great Project Kind", "Loại Đại Công Trình", "奇观类型")}
            data-testid="select-abode-gp-kind"
            onChange={(ev) => setSelectedGpKind(ev.currentTarget.value)}
          >
            {GREAT_PROJECT_KINDS.map((gp) => (
              <option key={gp.id} value={gp.id}>
                {uiText(lang, gp.en, gp.vi, gp.zh)}
              </option>
            ))}
          </select>
          <span
            style={{ display: "inline-flex" }}
            {...tipSpan(
              "ui:abode:btn:gp",
              uiText(lang, "Commission Great Project", "Khởi Công Đại Công Trình", "兴建个人奇观"),
              !canCommissionGp
                ? uiText(lang, "Requires Grade 4+ abode and qi density >= 1.5.", "Cần động phủ bậc 4+ và linh khí >= 1.5.", "需4阶及以上洞府且灵气浓度 >= 1.5。")
                : uiText(lang, "Commission a personal Great Project at your cave abode site.", "Khởi công Đại Công Trình cá nhân tại động phủ.", "在个人洞府发起大型奇观工程。"),
            )}
          >
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={busyOrLocked || !canCommissionGp}
              data-testid="btn-abode-commission-gp"
              onClick={() =>
                void onRunAction(
                  () => dispatchWindowCommand({ kind: "world_misc_op", op: "commission_own_great_project", target_id: data.place_id, aux_id: selectedGpKind, flag: null }),
                  "abode_heal",
                )
              }
            >
              {uiText(lang, "Commission Great Project", "Khởi Công Đại Công Trình", "兴建个人奇观")}
            </button>
          </span>
        </div>
      )}
    </section>
  );
}

function runActionSafe(
  run: AbodeHeaderActionsProps["onRunAction"],
  fn: () => Promise<WindowCommandResult>,
): Promise<void> {
  return run(fn, "abode_heal");
}
