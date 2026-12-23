import { useEffect, useRef, useState } from "react";
import {
  mountSpikeHost,
  SPIKE_INSTANCE_COUNT,
  type SpikeHostHandle,
  type SpikeRenderStats,
} from "./render/spike_scene.js";

const INITIAL_STATS: SpikeRenderStats = {
  geometries: 0,
  textures: 0,
  calls: 0,
  triangles: 0,
  points: 0,
  lines: 0,
  contextLostCount: 0,
  contextRestoredCount: 0,
  mountCycleCount: 0,
  mounted: false,
  instanceCount: SPIKE_INSTANCE_COUNT,
};

export function App() {
  const stageRef = useRef<HTMLDivElement | null>(null);
  const handleRef = useRef<SpikeHostHandle | null>(null);
  const [stats, setStats] = useState<SpikeRenderStats>(INITIAL_STATS);

  useEffect(() => {
    const stage = stageRef.current;
    if (stage === null) {
      return undefined;
    }
    const handle = mountSpikeHost(stage);
    handleRef.current = handle;
    setStats(handle.getStats());

    const timer = window.setInterval(() => {
      setStats(handle.getStats());
    }, 250);

    return () => {
      window.clearInterval(timer);
      handle.dispose();
      handleRef.current = null;
    };
  }, []);

  const handleToggleMount = (): void => {
    const handle = handleRef.current;
    if (handle === null) {
      return;
    }
    const next = handle.getStats().mounted
      ? handle.controls.unmount()
      : handle.controls.mount();
    setStats(next);
  };

  const handleRun30Cycles = (): void => {
    const handle = handleRef.current;
    if (handle === null) {
      return;
    }
    const result = handle.controls.runCycles(30);
    setStats(result.afterUnmount);
  };

  return (
    <main className="ttd-shell" data-theme="rosewood">
      <div ref={stageRef} className="ttd-stage" data-testid="webgl-stage" />
      <section className="ttd-hud-card" aria-label="WebGLRenderer Spike S3">
        <h1 className="ttd-hud-title">Dao Constellation · Spike S3</h1>
        <dl className="ttd-hud-grid">
          <dt className="ttd-hud-label">Instances</dt>
          <dd className="ttd-hud-value" data-testid="stat-instances">
            {stats.instanceCount}
          </dd>
          <dt className="ttd-hud-label">Geometries</dt>
          <dd className="ttd-hud-value" data-testid="stat-geometries">
            {stats.geometries}
          </dd>
          <dt className="ttd-hud-label">Textures</dt>
          <dd className="ttd-hud-value" data-testid="stat-textures">
            {stats.textures}
          </dd>
          <dt className="ttd-hud-label">Context Lost</dt>
          <dd className="ttd-hud-value" data-testid="stat-context-lost">
            {stats.contextLostCount}
          </dd>
          <dt className="ttd-hud-label">Mount Cycles</dt>
          <dd className="ttd-hud-value" data-testid="stat-cycles">
            {stats.mountCycleCount}
          </dd>
        </dl>
        <div className="ttd-hud-actions">
          <button
            type="button"
            className="ttd-btn"
            onClick={handleToggleMount}
            data-testid="btn-toggle-mount"
          >
            {stats.mounted ? "Unmount" : "Mount"}
          </button>
          <button
            type="button"
            className="ttd-btn ttd-btn-commit"
            onClick={handleRun30Cycles}
            data-testid="btn-run-cycles"
          >
            Run 30 Cycles
          </button>
        </div>
      </section>
    </main>
  );
}
