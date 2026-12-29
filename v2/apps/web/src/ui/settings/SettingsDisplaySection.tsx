/** Explains the 1280x720 layout ceiling when it holds the applied UI scale below the saved setting (`T-114`). */

import { useEffect, useState } from "react";
import { maxUiScalePct, readUiViewport } from "./settings_helpers.js";

export interface SettingsUiScaleCapNoteProps {
  readonly uiScale: number;
  readonly tx: (en: string, vi: string, zh: string) => string;
}

function readCapPct(): number {
  const { w, h } = readUiViewport();
  return maxUiScalePct(w, h);
}

/** Renders nothing while the window has room for the saved scale. */
export function SettingsUiScaleCapNote({ uiScale, tx }: SettingsUiScaleCapNoteProps) {
  const [capPct, setCapPct] = useState(readCapPct);
  useEffect(() => {
    const onResize = (): void => setCapPct(readCapPct());
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);
  if (uiScale <= capPct) return null;
  return (
    <div
      role="status"
      data-testid="settings-ui-scale-cap"
      style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}
    >
      {tx(
        `This window fits UI scale up to ${capPct}%. Your ${uiScale}% applies in a larger window.`,
        `Cửa sổ này chỉ vừa tỉ lệ giao diện tối đa ${capPct}%. Mức ${uiScale}% áp dụng khi cửa sổ lớn hơn.`,
        `当前窗口最多容纳 ${capPct}% 界面缩放，窗口更大时将应用 ${uiScale}%。`,
      )}
    </div>
  );
}
