/**
 * Pure stat grouping for the Combat tab, following v1 `character_window.gd` `COMBAT_GROUPS`:
 * wards, block, body shield, evade and Soul resistance are Defence; typed resistances are their own group.
 *
 * Strictly zero JSX, zero raw `#hex`/`rgb`/`hsl`, zero `as any`.
 */

export type CombatGroupId = "offence" | "defence" | "sustain" | "resistances";

/** Cultivation, craft, talent and world rows: real stats, but not fight numbers. */
const NON_COMBAT_RE = new RegExp(
  [
    "^(linh_can_|cultivation_|tu_vi|breakthrough|bare_|burn_life|sect_|combat_rating|lifespan|density|dan_doc|tam_ma)",
    "^(alchemy|pill_|herb_|field_|mission_|travel_|refin|talisman_(altar|ink|success|keep)|taming|beast_slots|co_duyen)",
    "^(qi_deviation|safe_failure|stealth|single_artifact|artifact_slots|bonus_slots|free_slots|hp_ratio|dao_|pavilion)",
    "^(ngo_tinh|can_cot|than_hon|khi_van|mi_luc)$",
    "_level$",
  ].join("|"),
);

/** Ordered: the first matching group wins, so `linh_luc_on_crit_pct` is Sustain and `resist_pen_pct` is Offence. */
const GROUP_RULES: readonly (readonly [CombatGroupId, RegExp])[] = [
  ["sustain", /linh_luc|khi_huyet|than_thuc|^hp_|^health_pct$|^qi_|leech|healing|regen|art_cost|cost_red|reserve|recharge|upkeep|talisman_(stock|cap)/],
  ["defence", /defen[cs]e|(^|_)def(_|$)|armou?r|block|shield|evad|dodge|parry|guard|mitig|(damage|dmg)_(taken|red)|(^|_)ward|soul_res|cleans|companion_health|escape/],
  ["offence", /^damage_layer_l[1-5]$|resist_pen|attack|(^|_)atk|damage|dmg|crit|pierce|penetrat|(^|_)pen(_|$)|accuracy|(^|_)hit|bleed|power|speed|convert|curse|element_affinity|stack_|status_duration|swarm|x_soul/],
  ["resistances", /resist|khang|immun/],
];

/** Combat group of a stat row, or `null` when it is not a fight number. */
export function classifyCombatStatGroup(statKey: string): CombatGroupId | null {
  const k = statKey.trim().toLowerCase();
  if (NON_COMBAT_RE.test(k)) return null;
  return GROUP_RULES.find(([, re]) => re.test(k))?.[0] ?? null;
}
