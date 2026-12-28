/**
 * Discovery & Rumor actions panel (`search`, `corroborate_discovery_clue`,
 * `discard_discovery_clue`, `track_set_rumor`) extracted from `PlacesPanelOverlay.tsx`
 * (`RC15-8A-P1-11`, `C04-01`). Named exports only so `overlay_registry.ts` skips it.
 */

import { useRef, useState } from "react";
import type { CharacterView, Command, DiscoveryClueDto, GreatProjectSummaryDto, PlaceDetailView, PlaceResidentSummaryDto } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import {
  FILTER_ROW_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  resolveGreatProjectArt,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../components/index.js";
import { buildDiscoveryCommand } from "./hud_overlays_helpers.js";

export { buildDiscoveryCommand };

export interface DiscoveryClueCard {
  readonly id: string;
  readonly label?: string;
  readonly corroborated?: boolean;
}

export interface HeldRelicSetChip {
  readonly setId: string;
  readonly label: string;
}

const DEFAULT_RELIC_SET_RUMORS: readonly HeldRelicSetChip[] = [
  { setId: "thanh_lien_bo", label: "Thanh Liên Bộ" },
  { setId: "huyen_thien_bo", label: "Huyền Thiên Bộ" },
  { setId: "cuu_u_bo", label: "Cửu U Bộ" },
];

export interface PlacesDiscoverySectionProps {
  readonly placeId: string;
  readonly placeKind: string;
  readonly playerAtPlace: boolean;
  readonly residents: readonly PlaceResidentSummaryDto[];
  readonly clues?: readonly (DiscoveryClueCard | DiscoveryClueDto)[];
  readonly heldSets?: readonly HeldRelicSetChip[];
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onResult?: (res: WindowCommandResult) => void;
  readonly onDispatch?: (cmd: Command) => Promise<WindowCommandResult>;
}

function normalizeClueEntry(c: DiscoveryClueCard | DiscoveryClueDto): DiscoveryClueCard {
  if ("clue_id" in c) {
    return { id: c.clue_id, label: c.text, corroborated: c.resolved };
  }
  return c;
}

/** Places & Discovery section exposing Search Wilds, Track Set Rumor, and Discovery Clue actions. */
export function PlacesDiscoverySection({
  placeId,
  placeKind: _placeKind,
  playerAtPlace,
  residents,
  clues = [],
  heldSets,
  busy,
  lang,
  onResult,
  onDispatch,
}: PlacesDiscoverySectionProps) {
  const [localBusy, setLocalBusy] = useState(false);
  const [selectedContactId, setSelectedContactId] = useState<string>(residents[0]?.person_id ?? "");
  const [clueIdDraft, setClueIdDraft] = useState("");
  const [rumorSetDraft, setRumorSetDraft] = useState("");
  const clueInputRef = useRef<HTMLInputElement | null>(null);
  const rumorInputRef = useRef<HTMLInputElement | null>(null);

  const effectiveContactId =
    residents.some((r) => r.person_id === selectedContactId)
      ? selectedContactId
      : (residents[0]?.person_id ?? "");

  const runDiscoveryOp = async (
    op: "search" | "corroborate_discovery_clue" | "discard_discovery_clue" | "track_set_rumor",
    targetId: string | null,
    auxId: string | null = null,
  ): Promise<void> => {
    setLocalBusy(true);
    const cmd = buildDiscoveryCommand(op, targetId, auxId);
    const res = await (onDispatch !== undefined ? onDispatch(cmd) : dispatchWindowCommand(cmd));
    setLocalBusy(false);
    if (res.ok) playUiCue("button_click");
    else playUiCue("refusal");
    onResult?.(res);
  };

  const disabled = busy || localBusy;
  const activeClueId = (clueInputRef.current?.value ?? clueIdDraft).trim();
  const activeRumorSet = (rumorInputRef.current?.value ?? rumorSetDraft).trim();
  const normalizedClues = clues.map(normalizeClueEntry);

  return (
    <section style={SECTION_STYLE} data-testid="places-discovery-section">
      <h3 style={SECTION_TITLE_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
          <img src="/assets/icons/ui/badge_search_lens.png" alt="" width={14} height={14} />
          {uiText(lang, "Discovery & Rumors", "Khám Phá & Tin Đồn", "探索与传闻")}
        </span>
        <span style={SUBTLE_LABEL_STYLE}>{normalizedClues.length}</span>
      </h3>

      <div style={FILTER_ROW_STYLE}>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={disabled || !playerAtPlace}
          data-testid="btn-places-search-wilds"
          onClick={() => void runDiscoveryOp("search", placeId)}
        >
          {uiText(lang, "Search Wilds", "Lục Tìm Hoang Dã", "搜寻荒野")}
        </button>

        <div style={{ display: "inline-flex", alignItems: "center", gap: 4, flex: 1, minWidth: 180 }}>
          <UncontrolledTextInput
            id="places-rumor-set-input"
            inputRef={rumorInputRef}
            className="ttd-input"
            ariaLabel={uiText(lang, "Relic set name or ID to track", "Tên hoặc mã bộ pháp bảo theo dõi", "追踪套装名称或编号")}
            placeholder={uiText(lang, "Relic set name or ID...", "Tên hoặc mã bộ pháp bảo...", "输入套装名称或编号...")}
            debounceMs={60}
            onRawInput={(raw) => setRumorSetDraft(raw.trim())}
            onCommit={(v) => setRumorSetDraft(v.trim())}
          />
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={disabled || activeRumorSet.length === 0}
            data-testid="btn-places-track-rumor"
            onClick={() => void runDiscoveryOp("track_set_rumor", activeRumorSet)}
          >
            {uiText(lang, "Track Rumor", "Theo Tin Đồn", "追踪传闻")}
          </button>
        </div>
      </div>

      <div style={{ display: "flex", alignItems: "center", flexWrap: "wrap", gap: 4 }} data-testid="places-quick-set-rumors">
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "1-Click Set Rumors:", "Theo nhanh bộ bảo:", "一键追踪套装传闻：")}
        </span>
        {(heldSets !== undefined && heldSets.length > 0 ? heldSets : DEFAULT_RELIC_SET_RUMORS).map((s) => (
          <button
            key={s.setId}
            type="button"
            className="ttd-wood-btn"
            style={{ fontSize: "var(--ttd-text-xs)", padding: "1px 7px" }}
            disabled={disabled}
            data-testid={`btn-track-set-${s.setId}`}
            onClick={() => void runDiscoveryOp("track_set_rumor", s.setId)}
          >
            {s.label}
          </button>
        ))}
      </div>

      {residents.length > 0 && (
        <label style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-xs)" }}>
          <span style={{ color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "Corroborate contact:", "Người đối chiếu:", "核验联系人：")}
          </span>
          <select
            className="ttd-input"
            aria-label={uiText(lang, "Corroborate contact", "Người đối chiếu", "核验联系人")}
            value={effectiveContactId}
            data-testid="select-places-clue-contact"
            onChange={(ev) => setSelectedContactId(ev.currentTarget.value)}
          >
            {residents.map((r) => (
              <option key={r.person_id} value={r.person_id}>
                {r.name}
              </option>
            ))}
          </select>
        </label>
      )}

      {normalizedClues.length > 0 ? (
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }} data-testid="places-clue-list">
          {normalizedClues.map((clue) => (
            <div
              key={clue.id}
              style={{
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                gap: 6,
                padding: "4px 6px",
                borderRadius: 2,
                border: "1px solid var(--ttd-parchment-border)",
                backgroundColor: "var(--ttd-row-paper)",
              }}
            >
              <span style={{ fontSize: "var(--ttd-text-caption)", color: "var(--ttd-ink-dark)" }}>
                {clue.label ?? clue.id}
                {clue.corroborated === true && (
                  <span style={{ ...PILL_BADGE_STYLE, marginLeft: 6 }}>
                    {uiText(lang, "Verified", "Đã xác thực", "已核验")}
                  </span>
                )}
              </span>
              <div style={{ display: "flex", gap: 4 }}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={disabled || !playerAtPlace || clue.corroborated === true || effectiveContactId.length === 0}
                  data-testid={`btn-clue-corroborate-${clue.id}`}
                  onClick={() => void runDiscoveryOp("corroborate_discovery_clue", clue.id, effectiveContactId)}
                >
                  {uiText(lang, "Corroborate", "Đối Chiếu", "核验")}
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={disabled}
                  data-testid={`btn-clue-discard-${clue.id}`}
                  onClick={() => void runDiscoveryOp("discard_discovery_clue", clue.id)}
                >
                  {uiText(lang, "Discard", "Hủy Bỏ", "丢弃")}
                </button>
              </div>
            </div>
          ))}
        </div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }} data-testid="places-clue-empty-hint">
            {uiText(
              lang,
              "No active clues recorded here yet — search the wilds to uncover leads.",
              "Chưa có manh mối nào tại đây — hãy lục tìm hoang dã để phát hiện đầu mối.",
              "此处暂无已记录线索——搜寻荒野以发掘端倪。",
            )}
          </div>
          <div style={FILTER_ROW_STYLE}>
            <UncontrolledTextInput
              id="places-clue-id-input"
              inputRef={clueInputRef}
              className="ttd-input"
              ariaLabel={uiText(lang, "Recorded discovery clue", "Manh mối đã ghi nhận", "已记录线索")}
              placeholder={uiText(lang, "Recorded clue...", "Nhập manh mối đã biết...", "输入已知线索...")}
              debounceMs={60}
              onRawInput={(raw) => setClueIdDraft(raw.trim())}
              onCommit={(v) => setClueIdDraft(v.trim())}
            />
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={disabled || !playerAtPlace || activeClueId.length === 0 || effectiveContactId.length === 0}
              data-testid="btn-places-corroborate-clue"
              onClick={() => void runDiscoveryOp("corroborate_discovery_clue", activeClueId, effectiveContactId)}
            >
              {uiText(lang, "Corroborate", "Đối Chiếu", "核验")}
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={disabled || activeClueId.length === 0}
              data-testid="btn-places-discard-clue"
              onClick={() => void runDiscoveryOp("discard_discovery_clue", activeClueId)}
            >
              {uiText(lang, "Discard", "Hủy Bỏ", "丢弃")}
            </button>
          </div>
        </div>
      )}
    </section>
  );
}

export interface PlacesGreatProjectSectionProps {
  readonly place: PlaceDetailView;
  readonly matchedProject: GreatProjectSummaryDto | undefined;
  readonly player: CharacterView | null;
  readonly playerAtPlace: boolean;
  readonly observerMode: boolean;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (action: string, amountLt: number) => Promise<void>;
}

/** Great Project Pledge / Fund / Repair / Rename panel with `needs_repair`, colocation & balance guards (`RC16-8A-P1-08`, `F04-15`). */
export function PlacesGreatProjectSection({
  place,
  matchedProject,
  player,
  playerAtPlace,
  observerMode,
  busy,
  lang,
  onRunAction,
}: PlacesGreatProjectSectionProps) {
  const fundInputRef = useRef<HTMLInputElement | null>(null);
  const renameInputRef = useRef<HTMLInputElement | null>(null);
  const [fundAmountText, setFundAmountText] = useState("100");
  const [renameText, setRenameText] = useState("");

  const rawAmt = (fundInputRef.current?.value ?? fundAmountText).trim();
  const parsedAmt = Number.parseFloat(rawAmt);
  const validAmt = Number.isFinite(parsedAmt) && parsedAmt > 0;
  const hasBalance = player === null || !validAmt || player.balance_lt >= parsedAmt;
  const hasProject = place.great_project_id !== null;
  const canActHere = !busy && !observerMode && hasProject && playerAtPlace;
  const needsRepair = matchedProject?.needs_repair === true;
  const canRename =
    canActHere &&
    player !== null &&
    matchedProject !== undefined &&
    (matchedProject.owner_player_id === player.person_id ||
      (matchedProject.founder_sect_id !== null &&
        matchedProject.founder_sect_id !== undefined &&
        matchedProject.founder_sect_id === player.sect_id));
  const cleanRename = (renameInputRef.current?.value ?? renameText).trim();

  return (
    <section style={SECTION_STYLE} data-testid="places-great-project-section">
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Great Project", "Đại Công Trình", "奇观工程")}</span>
        <span style={PILL_BADGE_STYLE}>{place.great_project_id ?? uiText(lang, "Site Slot", "Địa điểm", "工程位")}</span>
      </h3>
      {place.great_project_id !== null && (
        <img
          src={resolveGreatProjectArt(
            matchedProject?.kind ?? place.great_project_id,
            matchedProject?.stage ?? 0,
          )}
          alt={matchedProject?.name ?? place.great_project_id}
          style={{ width: "100%", height: 92, objectFit: "cover", borderRadius: 3, border: "1px solid var(--ttd-sepia-line)" }}
        />
      )}
      <div style={{ display: "flex", gap: 6, alignItems: "center", flexWrap: "wrap" }}>
        <UncontrolledTextInput
          id="places-fund-input"
          inputRef={fundInputRef}
          className="ttd-input"
          ariaLabel={uiText(lang, "Great project funding amount", "Số Linh Thạch đóng góp công trình", "奇观工程出资额")}
          defaultValue={fundAmountText}
          placeholder="100"
          debounceMs={60}
          onDebouncedChange={(raw) => setFundAmountText(raw.trim())}
          onCommit={(v) => setFundAmountText(v.trim())}
        />
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={!canActHere || !validAmt || !hasBalance}
          data-testid="btn-great-project-pledge"
          onClick={() => void onRunAction("pledge", parsedAmt)}
        >
          {uiText(lang, "Pledge", "Cam kết", "认捐")}
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          disabled={!canActHere || !validAmt || !hasBalance}
          data-testid="btn-great-project-fund"
          onClick={() => void onRunAction("fund", parsedAmt)}
        >
          {uiText(lang, "Fund", "Đóng góp", "出资")}
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={!canActHere || !needsRepair || !validAmt || !hasBalance}
          data-testid="btn-great-project-repair"
          onClick={() => void onRunAction("repair", parsedAmt)}
        >
          {uiText(lang, "Repair", "Tu sửa", "修缮")}
        </button>
      </div>
      {canRename && (
        <div style={{ display: "flex", gap: 6, alignItems: "center", flexWrap: "wrap", marginTop: 4 }}>
          <UncontrolledTextInput
            id="places-gp-rename-input"
            inputRef={renameInputRef}
            className="ttd-input"
            ariaLabel={uiText(lang, "Rename Great Project", "Đổi tên Đại Công Trình", "重命名奇观工程")}
            placeholder={uiText(lang, "New project name...", "Tên công trình mới...", "输入新工程名...")}
            debounceMs={60}
            onRawInput={(raw) => setRenameText(raw.trim())}
            onCommit={(v) => setRenameText(v.trim())}
          />
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={busy || cleanRename.length === 0}
            data-testid="btn-great-project-rename"
            onClick={() => void onRunAction(`name:${cleanRename}`, 0)}
          >
            {uiText(lang, "Rename", "Đổi Tên", "改名")}
          </button>
        </div>
      )}
    </section>
  );
}
