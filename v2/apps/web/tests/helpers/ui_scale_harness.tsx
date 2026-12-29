/** Browser harness mounting the real Settings dialog and Self-Made birth builder without WASM (`T-114`). */
import { StrictMode, useState } from "react";
import { createRoot } from "react-dom/client";
import type { SettingsPatch, SettingsView } from "@ttd/bridge-types";
import "../../src/theme/rosewood.css";
import type { AudioBusEngine } from "../../src/audio/index.js";
import type { L10nStore } from "../../src/l10n/index.js";
import { CustomBirthBuilder, createDefaultCustomBirth } from "../../src/ui/overlays/CustomBirthBuilder.js";
import { SettingsModal } from "../../src/ui/settings/SettingsModal.js";
import { DEFAULT_SETTINGS } from "../../src/ui/shell/shared_session.js";

const noop = (): void => {};
const audio: AudioBusEngine = { setMasterMute: noop, setBusVolumePct: noop } as never;
const l10n: L10nStore = {
  tExact: () => null, t: (key: string) => `[MISSING:${key}]`, activeLocale: () => "en", translateByEnglish: () => null,
} as never;

function Harness({ locale }: { readonly locale: "en" | "vi" }) {
  const [settings, setSettings] = useState<SettingsView>({ ...DEFAULT_SETTINGS, locale });
  const [open, setOpen] = useState(true);
  const [birth, setBirth] = useState(createDefaultCustomBirth);
  return (
    <main data-theme="rosewood" className="ttd-shell" style={{ overflow: "auto", padding: 12 }}>
      <div className="ttd-parchment-window" style={{ width: 560, padding: 12 }}>
        <CustomBirthBuilder value={birth} busy={false} cbMode={false} lang={locale} onChange={setBirth} />
      </div>
      <SettingsModal
        open={open} settings={settings} worldSeed="7" audioEngine={audio} l10n={l10n} busy={false}
        onPatchSettings={(patch: SettingsPatch) => setSettings((prev) => ({ ...prev, ...Object.fromEntries(Object.entries(patch).filter(([, v]) => v !== null)) }))}
        onClose={() => setOpen(false)}
      />
    </main>
  );
}

/** Mounts the harness into `#root`; `?locale=vi` selects Vietnamese. */
export function mountHarness(): void {
  const locale = new URLSearchParams(window.location.search).get("locale") === "vi" ? "vi" : "en";
  createRoot(document.getElementById("root")!).render(<StrictMode><Harness locale={locale} /></StrictMode>);
}
