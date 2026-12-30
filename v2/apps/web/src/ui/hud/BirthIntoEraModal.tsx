/**
 * `T-100` "Birth Into This Evolved Era" eligibility resolver & confirmation modal
 * dispatching `Command::BirthIntoEvolvedEra` for clean read-only Observer worlds.
 */

import { useEffect, useState, type CSSProperties } from "react";
import type { Command, ObserverDashboardView } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { CapsuleSwitch } from "../components/CapsuleSwitch.js";
import { RosewoodModalFrame } from "../components/RosewoodModalFrame.js";
import type { UiLang } from "../components/panel_styles.js";
import { dispatchWindowCommand, formatUserCommandError, type WindowCommandResult } from "../components/window_runtime.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";

function eraText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

function toLang(locale: string): UiLang {
  return locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE ? locale : "en";
}

export interface BirthIntoEraEligibility {
  readonly eligible: boolean;
  readonly reasonCode: string | null;
  readonly reasonText: string;
}

/** Localizes server `birth_into_era_reason` refusal codes across EN/VI/ZH/PSEUDO. */
export function formatBirthIntoEraReason(code: string | null | undefined, locale: string): string {
  switch ((code ?? "").trim()) {
    case "peek_only":
      return eraText(
        locale,
        "Observer Peek is read-only — detach to a clean Observer world to birth into an evolved era.",
        "Quan Sát Tạm không thể nhập thế — hãy bắt đầu một thế giới Quan Sát thuần khiết.",
        "观想预览模式无法入世——需在纯净只读观想世界中开启。",
      );
    case "sandbox_tainted":
      return eraText(
        locale,
        "Disabled: Sandbox / Thiên Đạo mode was enabled in this world.",
        "Không khả dụng: thế giới này đã bật Thiên Đạo Sandbox.",
        "不可用：当前世界已开启天道沙盒模式。",
      );
    case "decree_tainted":
      return eraText(
        locale,
        "Disabled: divine decrees were enacted in this Observer world.",
        "Không khả dụng: thế giới này đã ban hành sắc lệnh Thiên Đạo.",
        "不可用：当前观想世界已降下天道敕令。",
      );
    case "storyteller_tainted":
      return eraText(
        locale,
        "Disabled: storyteller rules or overrides were modified in this world.",
        "Không khả dụng: quy tắc Kể Chuyện của thế giới đã bị chỉnh sửa.",
        "不可用：当前世界的天道叙事规则已被修改。",
      );
    case "prior_mortal_life":
      return eraText(
        locale,
        "Disabled: this world already hosted a prior mortal player life.",
        "Không khả dụng: thế giới này đã từng có tiền thân phàm trần của người chơi.",
        "不可用：此世界已有过玩家凡尘宿身。",
      );
    case "world_tainted":
      return eraText(
        locale,
        "Disabled: this Observer world was cheated or edited.",
        "Không khả dụng: thế giới Quan Sát này đã bị chỉnh sửa hoặc gian lận.",
        "不可用：此观想世界已被修改或启用作弊。",
      );
    case "already_embodied":
      return eraText(
        locale,
        "Disabled: you already embody a mortal cultivator.",
        "Không khả dụng: bạn đang nhập thể một tu sĩ phàm trần.",
        "不可用：你当前已化身为凡尘修士。",
      );
    case "not_observer_mode":
    case "no_session":
    default:
      return eraText(
        locale,
        "Requires a clean read-only Observer world (0 decrees, no Sandbox, unmodified rules).",
        "Cần thế giới Quan Sát thuần đọc (0 sắc lệnh, không Sandbox, chưa sửa luật).",
        "需要纯净只读观想世界（0 道敕令、未启沙盒、未改规则）。",
      );
  }
}

/**
 * Resolves strict `T-100` eligibility from server `ObserverDashboardView` fields and clock flags.
 * Visible & enabled ONLY for clean read-only Observer worlds (`0` decrees, `!sandbox`, `!storyteller_tainted`).
 */
export function resolveBirthIntoEraEligibility(opts: {
  readonly dashboard: ObserverDashboardView | null;
  readonly peekOnly: boolean;
  readonly sandboxMode: boolean;
  readonly decreeCount: number;
  readonly locale: string;
  readonly overrideEligible?: boolean;
  readonly overrideReason?: string | null;
}): BirthIntoEraEligibility {
  const { dashboard, peekOnly, sandboxMode, decreeCount, locale, overrideEligible, overrideReason } = opts;
  if (peekOnly) {
    return { eligible: false, reasonCode: "peek_only", reasonText: formatBirthIntoEraReason("peek_only", locale) };
  }
  if (sandboxMode || dashboard?.sandbox_enabled === true) {
    return { eligible: false, reasonCode: "sandbox_tainted", reasonText: formatBirthIntoEraReason("sandbox_tainted", locale) };
  }
  if (decreeCount > 0 || (dashboard?.decree_count ?? 0) > 0) {
    return { eligible: false, reasonCode: "decree_tainted", reasonText: formatBirthIntoEraReason("decree_tainted", locale) };
  }
  if (overrideEligible !== undefined) {
    return {
      eligible: overrideEligible,
      reasonCode: overrideEligible ? null : (overrideReason ?? "not_observer_mode"),
      reasonText: overrideEligible
        ? eraText(
            locale,
            "Birth a fresh Fated QR1 mortal into this evolved era — Achievements, Codex, and Karma remain fully eligible.",
            "Nhập thế thành tu sĩ Thiên Định Luyện Khí tầng 1 vào kỷ nguyên đã tiến hóa — giữ trọn Thành Tựu, Đồ Giám và Nhân Quả.",
            "以此演进纪元重开天定炼气一层凡躯——完整保留成就、图鉴与因果资格。",
          )
        : formatBirthIntoEraReason(overrideReason, locale),
    };
  }
  if (dashboard?.can_birth_into_era === true) {
    return {
      eligible: true,
      reasonCode: null,
      reasonText: eraText(
        locale,
        "Birth a fresh Fated QR1 mortal into this evolved era — Achievements, Codex, and Karma remain fully eligible.",
        "Nhập thế thành tu sĩ Thiên Định Luyện Khí tầng 1 vào kỷ nguyên đã tiến hóa — giữ trọn Thành Tựu, Đồ Giám và Nhân Quả.",
        "以此演进纪元重开天定炼气一层凡躯——完整保留成就、图鉴与因果资格。",
      ),
    };
  }
  const code = dashboard?.birth_into_era_reason ?? "not_observer_mode";
  return { eligible: false, reasonCode: code, reasonText: formatBirthIntoEraReason(code, locale) };
}

interface OriginSpec {
  readonly id: "tan_tu" | "tong_mon" | "gia_toc";
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly detailEn: string;
  readonly detailVi: string;
  readonly detailZh: string;
}

const ORIGIN_SPECS: readonly OriginSpec[] = [
  {
    id: "tan_tu",
    en: "Rogue Cultivator",
    vi: "Tán Tu",
    zh: "江湖散修",
    detailEn: "30 Spirit Stones · Free & unaligned",
    detailVi: "30 Linh Thạch · Tự do không ràng buộc",
    detailZh: "30 灵石 · 无门无派自由身",
  },
  {
    id: "tong_mon",
    en: "Sect Disciple",
    vi: "Đệ Tử Tông Môn",
    zh: "宗门外门",
    detailEn: "65 Spirit Stones · Outer sect protection",
    detailVi: "65 Linh Thạch · Có tông môn che chở",
    detailZh: "65 灵石 · 宗门庇护与俸禄",
  },
  {
    id: "gia_toc",
    en: "Clan Scion",
    vi: "Gia Tộc Tử Đệ",
    zh: "世家子弟",
    detailEn: "120 Spirit Stones · Family resources",
    detailVi: "120 Linh Thạch · Tài nguyên gia tộc",
    detailZh: "120 灵石 · 家族资粮优渥",
  },
];

const CARD_BTN: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  alignItems: "flex-start",
  gap: 2,
  padding: "6px 8px",
  borderRadius: 3,
  border: "1px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-parchment-base)",
  color: "var(--ttd-ink-dark)",
  fontFamily: "var(--ttd-font-body)",
  cursor: "pointer",
  textAlign: "left",
};

const CARD_BTN_ACTIVE: CSSProperties = {
  ...CARD_BTN,
  border: "2px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-row-paper-sel)",
};

export interface BirthIntoEraModalProps {
  readonly open: boolean;
  readonly currentYear: number;
  readonly eraLabel: string;
  readonly locale: string;
  readonly onClose: () => void;
  /** Optional command override for unit tests; defaults to `dispatchWindowCommand`. */
  readonly onDispatchCommand?: (command: Command) => Promise<WindowCommandResult>;
  readonly onSuccess?: () => void;
}

/** Confirmation modal dispatching `Command::BirthIntoEvolvedEra` (`T-100`). */
export function BirthIntoEraModal({
  open,
  currentYear,
  eraLabel,
  locale,
  onClose,
  onDispatchCommand,
  onSuccess,
}: BirthIntoEraModalProps) {
  const [nameDraft, setNameDraft] = useState("");
  const [originId, setOriginId] = useState<OriginSpec["id"]>("tong_mon");
  const [gender, setGender] = useState<"m" | "f">("m");
  const [playthroughMode, setPlaythroughMode] = useState<"one_life" | "continue">("one_life");
  const [tribulationEnabled, setTribulationEnabled] = useState(true);
  const [submitting, setSubmitting] = useState(false);
  const [errorText, setErrorText] = useState<string | null>(null);

  useEffect(() => {
    if (open) setErrorText(null);
  }, [open]);

  if (!open) return null;

  const lang = toLang(locale);
  const handleConfirm = async (): Promise<void> => {
    if (submitting) return;
    setSubmitting(true);
    setErrorText(null);
    const trimmed = nameDraft.trim();
    const command: Command = {
      kind: "birth_into_evolved_era",
      name: trimmed.length > 0 ? trimmed : eraText(locale, "Nameless", "Vô Danh", "无名"),
      origin_id: originId,
      root_id: null,
      playthrough_mode: playthroughMode,
      gender,
      fighter_preset: null,
      portrait_key: null,
      tribulation_enabled: tribulationEnabled,
    };
    try {
      const dispatch = onDispatchCommand ?? dispatchWindowCommand;
      const res = await dispatch(command);
      if (!res.ok) {
        setErrorText(formatUserCommandError(res, lang));
        return;
      }
      if (typeof window !== "undefined") {
        window.dispatchEvent(
          new CustomEvent("ttd:toast", {
            detail: {
              kind: "milestone",
              title: eraText(
                locale,
                `Born into Year ${currentYear} (${eraLabel})`,
                `Đã nhập thế vào Năm ${currentYear} (${eraLabel})`,
                `已于第 ${currentYear} 年（${eraLabel}）入世重生`,
              ),
              detail: eraText(
                locale,
                "Full Achievements, Codex, and Karma eligibility preserved.",
                "Giữ nguyên đầy đủ Thành Tựu, Đồ Giám và Nhân Quả.",
                "成就、图鉴与因果资格完整保留。",
              ),
              iconUrl: "/assets/icons/ui/badge_cat_era.png",
            },
          }),
        );
      }
      onSuccess?.();
      onClose();
    } catch (err: unknown) {
      setErrorText(err instanceof Error ? err.message : String(err));
    } finally {
      setSubmitting(false);
    }
  };

  const footer = (
    <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, width: "100%" }}>
      <button type="button" className="ttd-v1-footer-btn" disabled={submitting} data-testid="btn-birth-era-cancel" onClick={onClose}>
        {eraText(locale, "Cancel", "Hủy", "取消")}
      </button>
      <button
        type="button"
        className="ttd-btn ttd-btn-compact ttd-btn-commit"
        disabled={submitting}
        data-testid="btn-birth-era-confirm"
        onClick={() => { void handleConfirm(); }}
      >
        {submitting
          ? eraText(locale, "Birthing...", "Đang nhập thế...", "正在入世...")
          : eraText(locale, "Birth Into This Era", "Nhập Thế Kỷ Nguyên Này", "入世此纪元")}
      </button>
    </div>
  );

  return (
    <RosewoodModalFrame
      portal
      scrimClose={!submitting}
      width={520}
      variant="parchment"
      locale={lang}
      emblemUrl="/assets/icons/ui/badge_cat_era.png"
      title={eraText(locale, "Birth Into This Evolved Era", "Nhập Thế Kỷ Nguyên Tiến Hóa", "入世演进纪元")}
      footer={footer}
      onClose={onClose}
      closeDisabled={submitting}
      closeTestId="btn-birth-era-close"
      testId="birth-into-era-modal"
      backdropTestId="birth-into-era-backdrop"
    >
      <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
        <div
          data-testid="birth-era-preservation-notice"
          style={{
            padding: "8px 10px",
            borderRadius: 3,
            border: "1.5px solid var(--ttd-jade)",
            backgroundColor: "var(--ttd-parchment-light)",
            color: "var(--ttd-ink-dark)",
            fontSize: "var(--ttd-text-compact)",
            lineHeight: 1.4,
          }}
        >
          <strong style={{ color: "var(--ttd-jade)" }}>
            {eraText(locale, `Clean Read-Only World · Year ${currentYear} (${eraLabel})`, `Thế Giới Thuần Khiết · Năm ${currentYear} (${eraLabel})`, `纯净演进世界 · 第 ${currentYear} 年（${eraLabel}）`)}
          </strong>
          <div style={{ marginTop: 3 }}>
            {eraText(
              locale,
              "Your new cultivator begins at Fated Qi Refining Layer 1 with zero divine interference. Full Achievements, Codex discovery, and Karma eligibility are preserved.",
              "Nhân vật mới khởi đầu ở Luyện Khí tầng 1 (Thiên Định) không có can thiệp Thiên Đạo. Giữ trọn quyền mở Thành Tựu, Đồ Giám và Nhân Quả.",
              "新角色将以天定炼气一层入世，全程无天道干预。完整保留成就、图鉴收录与因果结算资格。",
            )}
          </div>
        </div>

        {errorText !== null && (
          <div
            role="alert"
            data-testid="birth-era-error"
            style={{
              padding: "6px 8px",
              borderRadius: 3,
              border: "1px solid var(--ttd-cinnabar)",
              backgroundColor: "var(--ttd-parchment-recess)",
              color: "var(--ttd-cinnabar)",
              fontSize: "var(--ttd-text-compact)",
              fontWeight: 600,
            }}
          >
            {errorText}
          </div>
        )}

        <label style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
            {eraText(locale, "Protagonist Name", "Danh Xưng Nhân Vật", "角色姓名")}
          </span>
          <UncontrolledTextInput
            type="text"
            syncValue={nameDraft}
            onRawInput={setNameDraft}
            placeholder={eraText(locale, "Vô Danh (default)", "Vô Danh (mặc định)", "无名（默认）")}
            data-testid="input-birth-era-name"
            style={{
              minHeight: "var(--ttd-control-h, 28px)",
              padding: "4px 8px",
              borderRadius: 2,
              border: "1px solid var(--ttd-sepia-line)",
              backgroundColor: "var(--ttd-parchment-base)",
              color: "var(--ttd-ink-dark)",
              fontSize: "var(--ttd-text-compact)",
            }}
          />
        </label>

        <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
          <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
            {eraText(locale, "Origin", "Xuất Thân", "出身背景")}
          </span>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 6 }}>
            {ORIGIN_SPECS.map((spec) => {
              const active = originId === spec.id;
              return (
                <button
                  key={spec.id}
                  type="button"
                  disabled={submitting}
                  aria-pressed={active}
                  data-testid={`birth-era-origin-${spec.id}`}
                  style={active ? CARD_BTN_ACTIVE : CARD_BTN}
                  onClick={() => setOriginId(spec.id)}
                >
                  <strong style={{ fontSize: "var(--ttd-text-compact)" }}>{eraText(locale, spec.en, spec.vi, spec.zh)}</strong>
                  <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {eraText(locale, spec.detailEn, spec.detailVi, spec.detailZh)}
                  </span>
                </button>
              );
            })}
          </div>
        </div>

        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 8 }}>
          <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
              {eraText(locale, "Gender", "Giới Tính", "性别")}
            </span>
            <div style={{ display: "flex", gap: 5 }}>
              {(["m", "f"] as const).map((g) => (
                <button
                  key={g}
                  type="button"
                  disabled={submitting}
                  aria-pressed={gender === g}
                  data-testid={`birth-era-gender-${g}`}
                  className={`ttd-v1-tab ${gender === g ? "ttd-v1-tab-active" : ""}`}
                  style={{ flex: 1 }}
                  onClick={() => setGender(g)}
                >
                  {g === "m" ? eraText(locale, "Male", "Nam", "男") : eraText(locale, "Female", "Nữ", "女")}
                </button>
              ))}
            </div>
          </div>

          <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
              {eraText(locale, "Playthrough Mode", "Chế Độ Chơi", "游玩模式")}
            </span>
            <div style={{ display: "flex", gap: 5 }}>
              {(["one_life", "continue"] as const).map((m) => (
                <button
                  key={m}
                  type="button"
                  disabled={submitting}
                  aria-pressed={playthroughMode === m}
                  data-testid={`birth-era-mode-${m}`}
                  className={`ttd-v1-tab ${playthroughMode === m ? "ttd-v1-tab-active" : ""}`}
                  style={{ flex: 1 }}
                  onClick={() => setPlaythroughMode(m)}
                >
                  {m === "one_life"
                    ? eraText(locale, "One Life", "Nhất Sinh", "一世轮回")
                    : eraText(locale, "Continue", "Kế Thừa", "血脉延续")}
                </button>
              ))}
            </div>
          </div>
        </div>

        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, paddingTop: 4, borderTop: "1px solid var(--ttd-parchment-border)" }}>
          <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 600 }}>
            {eraText(locale, "Heavenly Tribulations", "Thiên Kiếp", "天劫考验")}
          </span>
          <CapsuleSwitch
            checked={tribulationEnabled}
            disabled={submitting}
            onChange={setTribulationEnabled}
            testId="toggle-birth-era-tribulation"
            ariaLabel={eraText(locale, "Heavenly Tribulations", "Thiên Kiếp", "天劫考验")}
            label={tribulationEnabled ? eraText(locale, "on", "bật", "开") : eraText(locale, "off", "tắt", "关")}
          />
        </div>
      </div>
    </RosewoodModalFrame>
  );
}
