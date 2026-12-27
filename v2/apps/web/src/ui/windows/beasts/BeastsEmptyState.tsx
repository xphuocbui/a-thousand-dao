/**
 * v1-faithful 2-column empty state inset shared by Spirit Beasts and Insect Colonies tabs.
 *
 * On wide desktop (`> 1500px`), renders a `420px` open warm-parchment left column
 * beside a right `.ttd-v1-inset` box with brass filigree rule, cinnabar commit
 * `Open Inventory ›` CTA, and carved rosewood `Codex: Beasts ›` button (`BST-04`).
 */

import { navigateToWindow, uiText, type UiLang } from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { playUiCue } from "../../../audio/ui_cues.js";

export interface BeastsEmptyStateProps {
  readonly kind: "beasts" | "colonies";
  readonly isWide: boolean;
  readonly lang: UiLang;
  readonly testId: "beasts-empty" | "colonies-empty";
}

/** v1-faithful empty companion state with cinnabar Inventory CTA and Codex link. */
export function BeastsEmptyState({
  kind,
  isWide,
  lang,
  testId,
}: BeastsEmptyStateProps) {
  const isBeasts = kind === "beasts";
  const heading = isBeasts
    ? uiText(lang, "Spirit Beasts (Linh Thú)", "Linh Thú", "灵兽")
    : uiText(lang, "Spirit Insects (Linh Trùng)", "Linh Trùng", "灵虫");
  const description = isBeasts
    ? uiText(
        lang,
        "You have no Spirit Beasts yet. Tame a defeated wild beast, hatch a Spirit Beast Egg (Trứng Linh Thú) from your Inventory, or acquire a starter egg at a Sect Beast Hall (Ngự Thú Đường).",
        "Chưa có linh thú. Hãy thu phục yêu thú hoang dã, ấp Trứng Linh Thú từ Hành Trang, hoặc nhận trứng khởi đầu tại Ngự Thú Đường của tông môn.",
        "尚无灵兽。可驯服野生灵兽，从行囊孵化灵兽蛋，或在宗门御兽堂获取初始灵兽蛋。",
      )
    : uiText(
        lang,
        "You have no Spirit Insect Colonies yet. Seek brood nests in the wilds, hatch a Brood item from your Inventory, or acquire spirit insect colonies at a Market or Sect Treasury.",
        "Chưa có trùng bầy. Hãy tìm ổ trùng nơi hoang dã, ấp ổ trùng từ Hành Trang, hoặc mua tại Phường Thị hay Tông Môn.",
        "尚无灵虫群。可在荒野寻觅虫巢，从行囊孵化虫卵，或在坊市、宗门宝库购得。",
      );

  const card = (
    <section
      className="ttd-v1-inset"
      data-testid={testId}
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 10,
        padding: "12px 14px",
        alignSelf: "start",
      }}
    >
      <div
        style={{
          fontFamily: "var(--ttd-font-body)",
          fontSize: "var(--ttd-text-compact)",
          fontWeight: 700,
          textTransform: "uppercase",
          letterSpacing: "0.04em",
          color: "var(--ttd-ink-dark)",
        }}
      >
        {heading}
      </div>

      <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />

      <p
        style={{
          margin: 0,
          fontSize: "var(--ttd-text-small)",
          lineHeight: 1.5,
          color: "var(--ttd-ink-dark)",
        }}
      >
        {description}
      </p>

      <div style={{ display: "flex", flexWrap: "wrap", gap: 8, paddingTop: 2 }}>
        <button
          type="button"
          className="ttd-btn ttd-btn-commit"
          data-testid={`btn-${kind}-empty-inventory`}
          onClick={() => {
            playUiCue("button_click");
            navigateToWindow("inventory");
          }}
        >
          {uiText(lang, "Open Inventory ›", "Mở Hành Trang ›", "打开行囊 ›")}
        </button>
        <button
          type="button"
          className="ttd-v1-footer-btn"
          data-testid={`btn-${kind}-empty-codex`}
          onClick={() => {
            playUiCue("button_click");
            navigateToWindow("codex", "", "beasts");
          }}
        >
          {uiText(lang, "Codex: Beasts ›", "Điển Tịch: Linh Thú ›", "图鉴：灵兽 ›")}
        </button>
      </div>
    </section>
  );

  const guideSteps = isBeasts
    ? [
        {
          icon: "/assets/icons/items/material_yeu_dan.png",
          title: uiText(lang, "1. Acquire an Egg", "1. Thu thập trứng thú", "1. 获取灵兽蛋"),
          body: uiText(lang, "Buy starter eggs at a Sect Beast Hall or claim wild drops.", "Mua tại Ngự Thú Đường hoặc nhặt từ yêu thú hoang dã.", "于宗门御兽堂购得或野外历练获取。"),
        },
        {
          icon: "/assets/icons/ui/win_beasts.png",
          title: uiText(lang, "2. Hatch & Feed", "2. Ấp nở & Cho ăn", "2. 孵化与投喂"),
          body: uiText(lang, "Hatch eggs here, then feed spirit cores to build loyalty.", "Ấp trứng tại đây và cho ăn yêu đan để tăng trung thành.", "在此孵化后投喂妖丹以提升忠诚度。"),
        },
        {
          icon: "/assets/icons/ui/badge_star_dao.png",
          title: uiText(lang, "3. Bind Natal Bond", "3. Lập Bản Mệnh", "3. 缔结本命"),
          body: uiText(lang, "Reach 70+ loyalty to forge a soul-linked combat partner.", "Đạt 70+ trung thành để lập khế ước bản mệnh xuất chiến.", "忠诚度达 70 以上可缔结本命契约并肩作战。"),
        },
      ]
    : [
        {
          icon: "/assets/icons/insects/thiet_khai.png",
          title: uiText(lang, "1. Find a Brood", "1. Tìm ổ trùng", "1. 寻觅虫卵"),
          body: uiText(lang, "Locate wild nests or trade for brood items at Markets.", "Tìm ổ trùng hoang dã hoặc mua tại Phường Thị.", "在荒野虫巢或坊市中获取灵虫卵。"),
        },
        {
          icon: "/assets/icons/hud/res_linh_thach.png",
          title: uiText(lang, "2. Breed & Sustain", "2. Sinh sôi & Nuôi dưỡng", "2. 繁育与供养"),
          body: uiText(lang, "Choose Breed mode or toggle LT Feed to grow your swarm.", "Chọn chế độ Sinh sản hoặc dùng Linh Thạch thay thức ăn.", "切换繁育模式或开启灵石代喂壮大虫群。"),
        },
        {
          icon: "/assets/icons/ui/badge_combat_jian.png",
          title: uiText(lang, "3. Deploy & Evolve", "3. Xuất trận & Tiến hóa", "3. 出战与进化"),
          body: uiText(lang, "Meet population milestones and feed materials to evolve.", "Đạt đủ số lượng và thêm linh tài để tiến hóa bầy trùng.", "达到种群阈值并投入灵材即可进化虫群。"),
        },
      ];

  const guideCard = (
    <section
      className="ttd-v1-inset"
      data-testid={`${kind}-acquisition-guide`}
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 8,
        padding: "12px 14px",
        alignSelf: "start",
      }}
    >
      <div
        style={{
          fontFamily: "var(--ttd-font-body)",
          fontSize: "var(--ttd-text-compact)",
          fontWeight: 700,
          textTransform: "uppercase",
          letterSpacing: "0.04em",
          color: "var(--ttd-ink-dark)",
        }}
      >
        {uiText(lang, "Companion Guide", "Cẩm Nang Đồng Hành", "灵宠指南")}
      </div>
      <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
      <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
        {guideSteps.map((step) => (
          <div
            key={step.title}
            style={{
              display: "flex",
              alignItems: "flex-start",
              gap: 8,
              padding: "6px 8px",
              borderRadius: 2,
              border: "1px solid var(--ttd-parchment-border)",
              backgroundColor: "var(--ttd-parchment-base)",
            }}
          >
            <span
              style={{
                width: 26,
                height: 26,
                flexShrink: 0,
                borderRadius: 2,
                border: "1px solid var(--ttd-brass-dim)",
                backgroundColor: "var(--ttd-lacquer-deep)",
                display: "inline-flex",
                alignItems: "center",
                justifyContent: "center",
              }}
            >
              <img src={step.icon} alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
            </span>
            <div style={{ minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>{step.title}</strong>
              <span style={{ fontSize: "var(--ttd-text-xs)", lineHeight: 1.4, color: "var(--ttd-ink-muted)" }}>{step.body}</span>
            </div>
          </div>
        ))}
      </div>
    </section>
  );

  if (!isWide) {
    return (
      <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
        {card}
        {guideCard}
      </div>
    );
  }

  return (
    <div
      style={{
        display: "grid",
        gridTemplateColumns: "minmax(0, 420px) minmax(0, 1fr)",
        gap: 12,
        alignItems: "start",
        flex: 1,
        minHeight: 0,
      }}
    >
      {guideCard}
      {card}
    </div>
  );
}
