/**
 * Lightweight `PlayerHudSummaryView` -> `CharacterView` adapter and fallback classifier (`T-147`).
 *
 * Allows routine shell HUD vitals polling to query `player_hud_summary` instead of full
 * `character_detail` while keeping every HUD consumer (`TopHudBar`, `PlayerPortraitDock`,
 * `HudOverlaysMount`, `useShellMedia`, `MapActionBubbles`) seamlessly typed and accurate.
 */

import type {
  BuildPreflightDto,
  CharacterView,
  PlayerHudSummaryView,
  SimError,
  StatSheetRowDto,
} from "@ttd/bridge-types";
import type { SimErrorWithDomain } from "../../client/port_protocol.js";
import { parseWireReply } from "../shell/shared_session.js";

/** Error-message prefix marking a mock/legacy host that does not implement `player_hud_summary`. */
export const UNSUPPORTED_HUD_SUMMARY_TAG = "unsupported_player_hud_summary:";

/** Decoded result of a HUD player query carrying both the projected view and raw summary. */
export interface DecodedPlayerHud {
  readonly character: CharacterView;
  readonly hudSummary: PlayerHudSummaryView | null;
}

const UNSUPPORTED_VIEW_DOMAIN_CODES: ReadonlySet<string> = new Set([
  "invalid_command",
  "unsupported_view",
  "unknown_view",
]);
const UNSUPPORTED_MSG_RE =
  /\b(?:unknown\s+variant|unknown\s+view|unsupported|unimplemented|not\s+implemented)\b/i;

function isUnsupportedWireCodeAndMessage(code: string | undefined, message: string): boolean {
  if (code === undefined || UNSUPPORTED_VIEW_DOMAIN_CODES.has(code)) return true;
  if (code === "bad_request") return UNSUPPORTED_MSG_RE.test(message);
  return false;
}

const SYNTHETIC_FORMATION_WARNING_PREFLIGHT: BuildPreflightDto = {
  total_art_count: 0,
  active_art_count: 0,
  active_art_ratio: "0 / 0",
  active_art_ids: [],
  stripped_arts: [],
  root_locked_arts: [],
  adapted_art_ids: [],
  has_zero_offense: false,
  scoped_matches: [],
  phantom_companion_sources: [],
  dead_healing: false,
  stance_clashes: [],
  coexisting_stance_labels: [],
  clock_conflict_summaries: [],
  stat_override_summaries: [],
  error_count: 0,
  warning_count: 1,
  positive_count: 0,
  is_clean: false,
};

/**
 * Attaches a minimal formation-warning `BuildPreflightDto` marker when
 * `WorldSummaryView.advisor.formation_issue` is true (`RC-W4BT147-02`).
 */
export function withFormationIssuePreflight(
  character: CharacterView,
  formationIssue: boolean,
): CharacterView {
  if (!formationIssue) return character;
  if ((character.preflight?.warning_count ?? 0) > 0 || (character.preflight?.error_count ?? 0) > 0) {
    return character;
  }
  return { ...character, preflight: SYNTHETIC_FORMATION_WARNING_PREFLIGHT };
}

function makeSyntheticStat(key: string, total: number, unit = "flat"): StatSheetRowDto {
  return {
    key,
    label: key,
    unit,
    total,
    breakdown: { label_key: key, total, steps: [] },
  };
}

function finiteNumber(value: unknown, fallback: number): number {
  return typeof value === "number" && Number.isFinite(value) ? value : fallback;
}

function optionalFiniteNumber(value: unknown): number | null {
  return typeof value === "number" && Number.isFinite(value) ? value : null;
}

function isFullPlayerHudSummary(value: Record<string, unknown>): value is PlayerHudSummaryView {
  return (
    typeof value["person_id"] === "string" &&
    typeof value["name"] === "string" &&
    typeof value["alive"] === "boolean" &&
    typeof value["age"] === "number"
  );
}

/**
 * Projects a lightweight `PlayerHudSummaryView` onto the `CharacterView` contract read by HUD widgets,
 * synthesizing only the 4 scalar `stats` rows read by `TopHudBar` / `hud_format` / `hud_advisor_alerts`.
 */
export function projectPlayerHudSummaryToCharacterView(
  hud: Partial<PlayerHudSummaryView>,
  opts?: { readonly formationIssue?: boolean },
): CharacterView {
  const stats: StatSheetRowDto[] = [];
  const tuViReq = optionalFiniteNumber(hud.tu_vi_req);
  if (tuViReq !== null) stats.push(makeSyntheticStat("tu_vi_req", tuViReq));
  const tuViRate = optionalFiniteNumber(hud.tu_vi_rate_season);
  if (tuViRate !== null) stats.push(makeSyntheticStat("tu_vi_rate_season", tuViRate));
  const sectContribution = optionalFiniteNumber(hud.sect_contribution);
  if (sectContribution !== null) stats.push(makeSyntheticStat("sect_contribution", sectContribution));
  const hpRatio = optionalFiniteNumber(hud.hp_ratio);
  if (hpRatio !== null) stats.push(makeSyntheticStat("hp_ratio", hpRatio, "pct"));

  const projected: CharacterView = {
    person_id: typeof hud.person_id === "string" ? hud.person_id : "",
    name: typeof hud.name === "string" ? hud.name : "",
    nickname: hud.nickname ?? null,
    is_player: true,
    alive: typeof hud.alive === "boolean" ? hud.alive : true,
    age: finiteNumber(hud.age, 0),
    lifespan_max: finiteNumber(hud.lifespan_max, 0),
    realm_index: finiteNumber(hud.realm_index, 0),
    realm_name: typeof hud.realm_name === "string" ? hud.realm_name : "",
    stage: finiteNumber(hud.stage, 0),
    level: finiteNumber(hud.level, 1),
    tu_vi: finiteNumber(hud.tu_vi, 0),
    dan_doc: finiteNumber(hud.dan_doc, 0),
    tam_ma: finiteNumber(hud.tam_ma, 0),
    sect_id: hud.sect_id ?? null,
    sect_name: hud.sect_name ?? null,
    sect_rank: hud.sect_rank ?? null,
    location_id: hud.location_id ?? null,
    location_name: hud.location_name ?? null,
    balance_lt: finiteNumber(hud.balance_lt, 0),
    combat_rating: optionalFiniteNumber(hud.combat_rating),
    stats,
    cong_phap: [],
    gear: [],
    traits: [],
    ties: [],
    formation: { preset_slot: "default", diagram_id: "", diagram_name: "", slotted_arts: 0 },
    co_residing: false,
    known_manuals: [],
    plain_arts: [],
    qualified_variant_elems: [],
    sex: hud.sex ?? null,
    portrait_path: hud.portrait_path ?? null,
    sect_contribution: sectContribution,
    hp_ratio: hpRatio,
    hp_cur: optionalFiniteNumber(hud.hp_cur),
    hp_max: optionalFiniteNumber(hud.hp_max),
  };
  return withFormationIssuePreflight(projected, opts?.formationIssue === true);
}

/** Decodes a `player_hud_summary` (or direct `character_detail`) reply for `useSessionViews`. */
export function decodePlayerHudReply(json: string): DecodedPlayerHud {
  const reply = parseWireReply(json);
  if (reply.kind === "player_hud_summary") {
    const hudSummary = isFullPlayerHudSummary(reply) ? reply : null;
    return { character: projectPlayerHudSummaryToCharacterView(reply), hudSummary };
  }
  if (reply.kind === "character_detail") {
    return { character: reply, hudSummary: null };
  }
  if (reply.kind === "error") {
    const unsupported = isUnsupportedWireCodeAndMessage(reply.error.code, reply.error.message);
    throw new Error(
      unsupported ? `${UNSUPPORTED_HUD_SUMMARY_TAG}${reply.error.message}` : reply.error.message,
    );
  }
  if (reply.kind === "sim_fault") {
    throw new Error(reply.reason);
  }
  throw new Error(`${UNSUPPORTED_HUD_SUMMARY_TAG}Unexpected reply kind: ${reply.kind}`);
}

/**
 * Returns true strictly when `player_hud_summary` failed because a fake/legacy host does not
 * implement that view (never triggers fallback on genuine domain errors, `sim_fault`, `timeout`, or `busy`).
 */
export function isUnsupportedHudSummaryError(error: SimError | null): boolean {
  if (error === null) return false;
  if (error.message.startsWith(UNSUPPORTED_HUD_SUMMARY_TAG)) return true;
  if (error.code !== "invalid_command") return false;
  const domainCode = (error as SimErrorWithDomain).domainCode;
  return isUnsupportedWireCodeAndMessage(domainCode, error.message);
}
