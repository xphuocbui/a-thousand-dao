/**
 * Tier-2 localization overlay manifest & batched loader for Browser WASM (`IC-W17-M1-02`).
 *
 * Fetches the exact 35 existing `assets/data/l10n/{en,zh_CN,vi}/*.json` overlay files
 * (`0` HTTP 404s) into the `Command::LoadGameDataFiles { files }` map so SimHost's
 * `Tier2L10nStore` localizes Events, Quests, Codex, Achievements, Attributes, and NPC dialogue.
 * Desktop Electron (`FsAssetSource`) loads these files natively from disk.
 */

export const SHARED_TIER2_L10N_FILES = [
  "l10n/en/meta_achievements.json",
  "l10n/en/meta_codex.json",
  "l10n/en/character_attributes.json",
  "l10n/en/events_stories.json",
  "l10n/en/events_hooks.json",
  "l10n/en/events_templates.json",
  "l10n/en/events_cultivation.json",
  "l10n/en/quest_templates.json",
  "l10n/en/ui_terms.json",
  "l10n/en/world_scripted_events.json",
  "l10n/en/cast_life_events.json",
  "l10n/en/observer_mode.json",
  "l10n/en/traits.json",
  "l10n/en/npc_dialogue_lines.json",
  "l10n/en/crafting_diagrams.json",
  "l10n/zh_CN/meta_achievements.json",
  "l10n/zh_CN/character_attributes.json",
  "l10n/zh_CN/events_stories.json",
  "l10n/zh_CN/events_hooks.json",
  "l10n/zh_CN/events_templates.json",
  "l10n/zh_CN/events_cultivation.json",
  "l10n/zh_CN/quest_templates.json",
  "l10n/zh_CN/ui_terms.json",
  "l10n/zh_CN/world_scripted_events.json",
  "l10n/zh_CN/cast_life_events.json",
  "l10n/zh_CN/traits.json",
  "l10n/zh_CN/npc_dialogue_lines.json",
  "l10n/zh_CN/crafting_diagrams.json",
  "l10n/vi/meta_achievements.json",
  "l10n/vi/meta_codex.json",
  "l10n/vi/character_attributes.json",
  "l10n/vi/ui_terms.json",
  "l10n/vi/observer_mode.json",
  "l10n/vi/traits.json",
  "l10n/vi/crafting_diagrams.json",
] as const;

async function fetchSingleTier2Overlay(
  relPath: string,
  files: Record<string, string>,
): Promise<boolean> {
  const url = `/assets/data/${relPath}`;
  try {
    const res = await fetch(url);
    if (!res.ok) {
      return false;
    }
    files[relPath] = await res.text();
    return true;
  } catch {
    return false;
  }
}

/**
 * Fetches all 35 existing Tier-2 `l10n/<locale>/<domain>.json` files into `files`
 * in bounded parallel batches. Returns the count of loaded overlay files.
 */
export async function fetchTier2L10nOverlaysIntoMap(
  files: Record<string, string>,
  batchSize = 8,
): Promise<number> {
  const step = Math.max(1, Math.trunc(batchSize));
  let loaded = 0;
  for (let i = 0; i < SHARED_TIER2_L10N_FILES.length; i += step) {
    const batch = SHARED_TIER2_L10N_FILES.slice(i, i + step);
    const results = await Promise.all(
      batch.map((relPath) => fetchSingleTier2Overlay(relPath, files)),
    );
    for (const ok of results) {
      if (ok) loaded += 1;
    }
  }
  return loaded;
}
