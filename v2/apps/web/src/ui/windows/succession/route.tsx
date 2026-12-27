/**
 * Auto-registered `succession` full-screen Samsara & Succession hall (`V19` SU-01..SU-05).
 *
 * Mounted inside `<FullScreenParchmentShell kind="succession" columnWidth={1440}>`
 * with sticky `SuccessionKarmaBar`, dark rosewood `SuccessionEpitaphPlaque` (removing
 * the wrong `thien_dao_header.png` banner), 2-column `HEIRS` vs `REBIRTH & HEIRLOOM`
 * split, collapsible `LineageTreeCanvas` (hidden when `heirs.length === 0`), and
 * sticky `SuccessionActionBar` footer.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { InventoryView, SettingsView, SuccessionDetailView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { NonCombatFxController } from "../../../render/fx/non_combat_fx.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { useSimSession } from "../../hud/use_world_session.js";
import { useEffectiveReducedMotion } from "../fight/reduced_motion.js";
import { FullScreenParchmentShell } from "../../components/FullScreenParchmentShell.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  WATERMARK_BAGUA_URL,
  clearPostDeathSuccession,
  closeActiveFullScreen,
  formatUserCommandError,
  navigateToWindow,
  syncFullScreenBackVisible,
  uiText,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
  type WindowCommandResult,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { LineageTreeCanvas } from "../../widgets/LineageTreeCanvas.js";
import {
  getCachedPortraitManifest,
  loadPortraitManifest,
  type PortraitManifest,
} from "../character/portrait_resolver.js";
import {
  SUCCESSION_MEMORIAL_ICON,
  buildSuccessionLineageGraph,
} from "./succession_helpers.js";
import { SuccessionActionBar, type SuccessionArmedAction } from "./SuccessionActionBar.js";
import { SuccessionEpitaphPlaque } from "./SuccessionEpitaphPlaque.js";
import {
  SuccessionHeirloomsSection,
  SuccessionHeirsSection,
  type ExtendedHeirCandidateDto,
  type ExtendedItemCardDto,
} from "./SuccessionHeirGrid.js";
import { SuccessionKarmaBar } from "./SuccessionKarmaBar.js";
import { useSuccessionInventory } from "./use_succession_inventory.js";

export const route: WindowRouteMeta = {
  kind: "succession",
  surface: "full_screen",
  titleKey: "ui.succession.title",
};

type ExtendedSuccessionDetailView = Omit<SuccessionDetailView, "heirs"> & {
  readonly heirs: ExtendedHeirCandidateDto[];
};

type SuccessionRouteProps = WindowRouteProps & {
  readonly onClose?: () => void;
  readonly onSetPostDeathLock?: (postDeath: boolean) => void;
};

function requestFullScreenClose(onClose?: () => void, unlock = true): void {
  if (unlock) {
    clearPostDeathSuccession();
    syncFullScreenBackVisible(true, "succession");
  }
  if (typeof onClose === "function") {
    onClose();
    return;
  }
  closeActiveFullScreen();
}

function SuccessionScreen({ locked, onClose, onSetPostDeathLock }: SuccessionRouteProps) {
  const lang = useWindowLocale();
  const { openOverlay } = useSimSession();
  const { revision } = useWindowRuntimeEpoch();
  const fxStageRef = useRef<HTMLDivElement | null>(null);
  const fxRef = useRef<NonCombatFxController | null>(null);
  const [selectedHeirId, setSelectedHeirId] = useState<string | null>(null);
  const [armedAction, setArmedAction] = useState<SuccessionArmedAction | null>(null);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const [loadingStalled, setLoadingStalled] = useState(false);
  const [showLineageTree, setShowLineageTree] = useState(true);
  const [manifest, setManifest] = useState<PortraitManifest | null>(() => getCachedPortraitManifest());

  useEffect(() => {
    setArmedAction(null);
  }, [selectedHeirId]);

  const settingsQuery = useWindowQuery<SettingsView & { readonly kind: "settings" }>(
    "settings",
    { kind: "settings" },
  );
  const reducedMotion = useEffectiveReducedMotion(settingsQuery.data?.reduced_motion);

  useEffect(() => {
    const controller = new NonCombatFxController(reducedMotion);
    fxRef.current = controller;
    if (fxStageRef.current !== null) {
      controller.attachOverlay(fxStageRef.current);
    }
    return () => {
      controller.dispose();
      fxRef.current = null;
    };
  }, []);

  useEffect(() => {
    fxRef.current?.setReducedMotion(reducedMotion);
  }, [reducedMotion]);

  useEffect(() => {
    if (manifest !== null) return undefined;
    let cancelled = false;
    void loadPortraitManifest().then((loaded) => {
      if (!cancelled && loaded !== null) setManifest(loaded);
    });
    return () => {
      cancelled = true;
    };
  }, [manifest]);

  const query = useWindowQuery<ExtendedSuccessionDetailView & { readonly kind: "succession_detail" }>(
    "succession_detail",
    { kind: "succession_detail" },
  );
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "succession_heirlooms_inv",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 500 },
  );

  const data = query.data;
  const activeHeirObj =
    selectedHeirId !== null
      ? (data?.heirs.find((h) => h.person_id === selectedHeirId) ?? data?.heirs[0] ?? null)
      : (data?.heirs[0] ?? null);

  const { allInvItems, transferableHeirlooms, lockFlagsVerified, invPageError } =
    useSuccessionInventory(
      invQuery.data?.items as readonly ExtendedItemCardDto[] | undefined,
      invQuery.data?.total ?? 0,
      revision,
      activeHeirObj?.realm_index ?? null,
    );

  useEffect(() => {
    if (!query.loading || data !== null) {
      setLoadingStalled(false);
      return undefined;
    }
    const timer = setTimeout(() => setLoadingStalled(true), 5000);
    return () => clearTimeout(timer);
  }, [data, query.loading]);

  useEffect(() => {
    if (data === null) return;
    onSetPostDeathLock?.(data.post_death);
    if (data.post_death) {
      syncFullScreenBackVisible(false, "succession");
    } else {
      clearPostDeathSuccession();
      syncFullScreenBackVisible(true, "succession");
    }
  }, [data?.post_death, onSetPostDeathLock]);

  const runAction = async (
    fn: () => Promise<WindowCommandResult>,
    pulseSamsara = false,
    exitOnSuccess = false,
    openTitleOnSuccess = false,
  ): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      if (pulseSamsara) {
        playGameSfx("breakthrough_success");
        fxRef.current?.trigger("succession", { intensity: 0.85, durationSec: 1.4 });
      } else {
        playUiCue("button_click");
      }
      setArmedAction(null);
      query.refetch();
      invQuery.refetch();
      if (exitOnSuccess) {
        onSetPostDeathLock?.(false);
        requestFullScreenClose(onClose, true);
        if (openTitleOnSuccess) openOverlay("title_new_game");
      }
    } else {
      playUiCue("refusal");
    }
  };

  const handleReturnToTitle = (): void => {
    onSetPostDeathLock?.(false);
    requestFullScreenClose(onClose, true);
    openOverlay("title_new_game");
  };

  const actionDisabled = busyCmd || (!(data?.post_death ?? false) && locked);
  const karmaTotal = data !== null ? data.karma_total : null;
  const activeHeir = activeHeirObj?.person_id ?? null;
  const activeHeirKarmaCost =
    activeHeirObj !== null && typeof activeHeirObj.karma_cost === "number"
      ? activeHeirObj.karma_cost
      : null;
  const insufficientKarma =
    karmaTotal !== null && activeHeirKarmaCost !== null && karmaTotal < activeHeirKarmaCost;
  const canRetirePeacefully = data !== null ? data.can_retire_peacefully : false;

  const lineageGraph = useMemo(() => {
    if (data === null) return null;
    return buildSuccessionLineageGraph(data, manifest, lang);
  }, [data, lang, manifest]);

  return (
    <FullScreenParchmentShell
      kind="succession"
      columnWidth={1440}
      testId="window-succession"
      stickyHeader={
        data !== null ? (
          <SuccessionKarmaBar
            karmaTotal={karmaTotal}
            spendKarma={activeHeirKarmaCost}
            postDeath={data.post_death}
            lang={lang}
          />
        ) : undefined
      }
      footer={
        data !== null ? (
          <SuccessionActionBar
            postDeath={data.post_death}
            sandboxActive={data.sandbox_active}
            canDetachObserver={data.can_detach_observer}
            canRetirePeacefully={canRetirePeacefully}
            playthroughMode={data.playthrough_mode}
            heirCount={data.heirs.length}
            activeHeirId={activeHeir}
            activeHeirName={activeHeirObj?.name ?? null}
            activeHeirKarmaCost={activeHeirKarmaCost}
            defaultHeirKarmaCost={typeof data.heirs[0]?.karma_cost === "number" ? data.heirs[0].karma_cost : null}
            karmaTotal={karmaTotal}
            insufficientKarma={insufficientKarma}
            armedAction={armedAction}
            onArm={setArmedAction}
            busyCmd={busyCmd}
            actionDisabled={actionDisabled}
            lang={lang}
            onLivingExit={() => requestFullScreenClose(onClose, true)}
            onRunAction={runAction}
          />
        ) : undefined
      }
    >
      <div
        ref={fxStageRef}
        data-post-death={data?.post_death ? "true" : "false"}
        style={{ position: "relative", display: "flex", flexDirection: "column", gap: 10 }}
      >
        <img
          src={WATERMARK_BAGUA_URL}
          alt=""
          aria-hidden="true"
          data-testid="succession-hall-bagua-watermark"
          style={{
            position: "fixed",
            left: "50%",
            top: "52%",
            transform: "translate(-50%, -50%)",
            width: 420,
            height: 420,
            objectFit: "contain",
            opacity: 0.06,
            pointerEvents: "none",
            zIndex: 0,
          }}
        />
        {cmdStatus !== null && (
          <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="succession-command-status">
            {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
          </div>
        )}

        {invPageError !== null && (
          <div style={ERROR_NOTICE_STYLE} role="alert" data-testid="succession-inv-page-warning">
            {uiText(lang, `Partial heirloom list loaded (${invPageError}).`, `Chỉ tải được một phần di vật (${invPageError}).`, `仅载入部分遗物（${invPageError}）。`)}
          </div>
        )}

        {query.loading && data === null && (
          <div style={{ ...NOTICE_STYLE, display: "flex", flexDirection: "column", gap: 6 }}>
            <span>{uiText(lang, "Loading lineage ledger...", "Đang tải sổ truyền thừa...", "正在载入传承录...")}</span>
            {loadingStalled && (
              <div style={FILTER_ROW_STYLE}>
                <button type="button" className="ttd-wood-btn" data-testid="btn-succession-loading-retry" onClick={() => query.refetch()}>
                  {uiText(lang, "Retry", "Thử lại", "重试")}
                </button>
                <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" data-testid="btn-succession-loading-title" onClick={handleReturnToTitle}>
                  {uiText(lang, "Return to Title", "Về màn hình chính", "返回标题")}
                </button>
              </div>
            )}
          </div>
        )}

        {query.error !== null && (
          <div style={{ ...ERROR_NOTICE_STYLE, display: "flex", flexDirection: "column", gap: 6 }} role="alert" data-testid="succession-error-box">
            <span>{formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}</span>
            <div style={FILTER_ROW_STYLE}>
              <button type="button" className="ttd-wood-btn" data-testid="btn-succession-retry" onClick={() => query.refetch()}>
                {uiText(lang, "Retry", "Thử lại", "重试")}
              </button>
              <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" data-testid="btn-succession-error-title" onClick={handleReturnToTitle}>
                {uiText(lang, "Return to Title", "Về màn hình chính", "返回标题")}
              </button>
            </div>
          </div>
        )}

        {data !== null && (
          <>
            <SuccessionEpitaphPlaque data={data} lang={lang} />

            {data.post_death && (
              <div style={ERROR_NOTICE_STYLE}>
                {uiText(
                  lang,
                  "This life has ended. Return-to-map is disabled until you choose an heir, detach to Observer mode, or end this playthrough.",
                  "Đời này đã khép lại. Không thể quay về bản đồ trước khi chọn người kế vị, chuyển sang Quan Sát hoặc kết thúc kiếp này.",
                  "此世已终。须择定继承人、转为观察模式或结束本局后方可返回。",
                )}
              </div>
            )}

            {/* v1 Two-Column Split: HEIRS left vs REBIRTH & HEIRLOOM right */}
            <div
              data-testid="succession-two-col-hall"
              style={{
                display: "grid",
                gridTemplateColumns: "repeat(auto-fit, minmax(420px, 1fr))",
                gap: 12,
                alignItems: "start",
              }}
            >
              <SuccessionHeirsSection
                heirs={data.heirs}
                activeHeirId={activeHeir}
                karmaTotal={karmaTotal}
                postDeath={data.post_death}
                manifest={manifest}
                lang={lang}
                onSelectHeir={setSelectedHeirId}
              />

              <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
                <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 8 }} data-testid="succession-rebirth-panel">
                  <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
                    {uiText(lang, "REBIRTH — +16 YEARS", "LUÂN HỒI — +16 NĂM", "轮回转世 — +16年")}
                  </strong>
                  <hr style={FILIGREE_RULE_STYLE} />
                  <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
                    {data.post_death
                      ? uiText(
                          lang,
                          "To begin a fresh mortal incarnation without passing the mantle to an heir, choose End this playthrough in the bar below to open New Game.",
                          "Để bắt đầu một kiếp mới mà không truyền vị cho người kế thừa, hãy chọn Kết Thúc Lượt Chơi ở thanh bên dưới để mở Màn Hình Mới.",
                          "若欲不经继承而开启新世，请在底部选择结束本局以开启新游。",
                        )
                      : uiText(
                          lang,
                          "Your mortal life continues. Plan heirs and prepare heirlooms here, or choose Retire Peacefully once eligible — rebirth paths unlock when this life concludes.",
                          "Đời tu hành vẫn đang tiếp diễn. Hãy chuẩn bị người kế vị và di vật tại đây, hoặc Quy Ẩn Thanh Nhàn khi đủ điều kiện — các đường luân hồi sẽ mở khi kiếp này khép lại.",
                          "此世修行尚未终结。可在此筹划继承人与遗物，或达标后安然归隐——轮回转世路径将于此世终结后开启。",
                        )}
                  </p>
                  <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 6 }}>
                    {(
                      [
                        {
                          id: "rogue",
                          title: uiText(lang, "Rogue Cultivator", "Tán Tu", "散修出身"),
                          desc: uiText(lang, "Unbound wanderer starting free of sect obligations.", "Tự do hành tẩu không vướng quy củ tông môn.", "自由散修，无宗门束缚。"),
                        },
                        {
                          id: "sect",
                          title: uiText(lang, "Sect Disciple", "Đệ Tử Tông Môn", "宗门弟子"),
                          desc: uiText(lang, "Guided start with sect stipend, library, and missions.", "Khởi đầu có bổng lộc, tàng kinh các và nhiệm vụ.", "享有宗门俸禄、藏经与任务指引。"),
                        },
                        {
                          id: "clan",
                          title: uiText(lang, "Clan Heir", "Hậu Duệ Thế Gia", "世家传人"),
                          desc: uiText(lang, "Inherited bloodline renown and family spiritual roots.", "Thừa hưởng danh vọng huyết mạch và linh căn gia tộc.", "承袭世家声望与族脉底蕴。"),
                        },
                      ] as const
                    ).map((path) => (
                      <div
                        key={path.id}
                        style={{
                          padding: "6px 8px",
                          borderRadius: 2,
                          border: "1px solid var(--ttd-parchment-border)",
                          backgroundColor: "var(--ttd-parchment-base)",
                          display: "flex",
                          flexDirection: "column",
                          gap: 3,
                        }}
                      >
                        <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>{path.title}</strong>
                        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.35 }}>{path.desc}</span>
                      </div>
                    ))}
                  </div>
                </section>

                <SuccessionHeirloomsSection
                  items={transferableHeirlooms}
                  totalItems={invQuery.data?.total ?? allInvItems.length}
                  lockFlagsVerified={lockFlagsVerified}
                  lang={lang}
                />
              </div>
            </div>

            {/* Lineage Tree (open by default even when heirs.length === 0 for full ceremonial weight) */}
            {lineageGraph !== null && (
              <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}>
                <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 6, fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
                    <img src={SUCCESSION_MEMORIAL_ICON} alt="" aria-hidden="true" width={16} height={16} decoding="sync" />
                    {uiText(lang, "Blood & Master-Disciple Lineage Tree", "Gia Phả Huyết Mạch & Sư Môn", "血脉与师门谱系")}
                  </span>
                  <button
                    type="button"
                    className="ttd-wood-btn"
                    data-testid="btn-succession-toggle-tree"
                    onClick={() => setShowLineageTree((v) => !v)}
                  >
                    {showLineageTree
                      ? uiText(lang, "Hide Tree", "Ẩn gia phả", "隐藏谱系")
                      : uiText(lang, "Show Lineage Tree", "Xem gia phả", "展开谱系")}
                  </button>
                </div>
                {showLineageTree && (
                  <LineageTreeCanvas
                    nodes={lineageGraph.nodes}
                    edges={lineageGraph.edges}
                    locale={lang}
                    height={250}
                    nodeMinWidth={196}
                    nodeMaxWidth={220}
                    onSelectPerson={(personId) => {
                      if (data.heirs.some((h) => h.person_id === personId)) {
                        setSelectedHeirId(personId);
                      } else if (!data.post_death) {
                        navigateToWindow("character", personId);
                      }
                    }}
                  />
                )}
              </section>
            )}
          </>
        )}
      </div>
    </FullScreenParchmentShell>
  );
}

export default SuccessionScreen;
