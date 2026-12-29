/** Browser harness mounting mirrored `UncontrolledTextInput`s and real migrated panels without WASM (T-115). */
import { StrictMode, useState } from "react";
import { createRoot } from "react-dom/client";
import "../../src/theme/rosewood.css";
import { ObserverWatchlistPopover } from "../../src/ui/hud/ObserverWatchlistPopover.js";
import { UncontrolledTextInput } from "../../src/ui/input/index.js";
import { GOD_MAP_PICK_RESULT_EVENT } from "../../src/ui/overlays/god_mode_state_store.js";
import { GodModeWorldForgeTab } from "../../src/ui/overlays/god_mode_world_forge_tab.js";

const noop = (): void => {};

function Mirrored() {
  const [text, setText] = useState("");
  const [open, setOpen] = useState(true);
  Object.assign(window, { __setText: setText });
  return (
    <div>
      {open && <UncontrolledTextInput data-testid="mirror" syncValue={text} onRawInput={setText} maxLengthCommit={12} />}
      <output data-testid="mirror-state">{text}</output>
      {/* mousedown is prevented so the field keeps focus while it is cleared. */}
      <button type="button" data-testid="mirror-clear" onMouseDown={(ev) => ev.preventDefault()} onClick={() => setText("")}>Clear</button>
      <button type="button" data-testid="mirror-toggle" onClick={() => setOpen((v) => !v)}>Toggle</button>
    </div>
  );
}

/** A parent that echoes 40 ms late: a controlled input would lose nearly every fast keystroke here. */
function Lagging() {
  const [text, setText] = useState("");
  return (
    <div>
      <UncontrolledTextInput data-testid="lag" syncValue={text} onRawInput={(raw) => { setTimeout(() => setText(raw), 40); }} />
      <output data-testid="lag-state">{text}</output>
    </div>
  );
}

function Harness() {
  return (
    <div style={{ display: "grid", gridTemplateColumns: "520px 420px", gap: 16, padding: 12 }}>
      <div>
        <Mirrored />
        <Lagging />
        <ObserverWatchlistPopover
          open npcs={[]} sects={[]} arcs={[]} memorials={[]} autoPausePreset="story" spoilerSafeDuels={false}
          onChangePreset={noop} onToggleSpoilerSafe={noop} onClose={noop}
        />
      </div>
      <GodModeWorldForgeTab
        lang="en" mode="forge" ops={[]} selectedOpId="" opFlag={false} data={null} busyCmd={false} sandboxOn
        onSelectOp={noop} onChangeOpFlag={noop} onPickNpc={(cb) => cb("p5267")} onPickOnMap={noop}
        onDispatchStructuredOp={(payload) => Object.assign(window, { __op: payload })} onRunAction={async () => {}}
      />
    </div>
  );
}

/** Mounts the harness into `#root`. */
export function mountHarness(): void {
  Object.assign(window, {
    __pickPlace: (entityId: string) =>
      window.dispatchEvent(new CustomEvent(GOD_MAP_PICK_RESULT_EVENT, { detail: { entityId, req: { field: "forge_cult_place" } } })),
  });
  createRoot(document.getElementById("root")!).render(<StrictMode><Harness /></StrictMode>);
}
