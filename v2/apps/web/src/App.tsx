import { useCallback, useEffect, useRef, useState, type CSSProperties } from "react";
import type {
  ClientTransport,
  FrontendBlock,
  ProvinceListView,
  WireReply,
  WireRequest,
  WorldSummaryView,
} from "@ttd/bridge-types";
import { createGameClient, detectClientTransport } from "./client/create_client.js";
import type { PortGameClient } from "./client/port_protocol.js";
import {
  mountSpikeHost,
  SPIKE_INSTANCE_COUNT,
  type SpikeHostHandle,
  type SpikeRenderStats,
} from "./render/spike_scene.js";

const PROVINCE_PAGE_SIZE = 8;
const Y200_FIXTURE_URL = "/fixtures/y200_prestate.json";
const LENS_CYCLE = ["sect_realms", "qi_density", "population", "tax_base"] as const;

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

const TOP_BAR_STYLE: CSSProperties = {
  position: "absolute",
  top: 10,
  left: 10,
  right: 10,
  display: "flex",
  flexWrap: "nowrap",
  alignItems: "center",
  gap: 8,
  padding: "6px 12px",
  backgroundColor: "var(--ttd-recess)",
  border: "1px solid var(--ttd-brass)",
  borderRadius: 4,
  boxShadow: "0 6px 20px rgba(0, 0, 0, 0.5)",
  fontSize: 12,
  pointerEvents: "auto",
  zIndex: 20,
  overflow: "hidden",
};

const STAT_CHIP_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  minWidth: 0,
  padding: "1px 8px",
  borderLeft: "1px solid var(--ttd-gilt)",
  fontVariantNumeric: "tabular-nums",
};

const CHIP_LABEL_STYLE: CSSProperties = {
  fontSize: 10,
  color: "var(--ttd-bone)",
  opacity: 0.72,
  textTransform: "uppercase",
  letterSpacing: "0.04em",
  whiteSpace: "nowrap",
};

const CHIP_VALUE_STYLE: CSSProperties = {
  fontSize: 12,
  fontWeight: 600,
  color: "var(--ttd-amber-wood)",
  whiteSpace: "nowrap",
};

const PROVINCE_PANEL_STYLE: CSSProperties = {
  position: "absolute",
  top: 72,
  right: 10,
  width: 460,
  maxWidth: "calc(100vw - 20px)",
  padding: "10px 12px",
  backgroundColor: "var(--ttd-recess)",
  border: "1px solid var(--ttd-brass)",
  borderRadius: 4,
  boxShadow: "0 8px 24px rgba(0, 0, 0, 0.55)",
  fontSize: 12,
  pointerEvents: "auto",
  zIndex: 10,
};

const TABLE_CELL_STYLE: CSSProperties = {
  padding: "4px 6px",
  borderBottom: "1px solid var(--ttd-tile-edge)",
  fontVariantNumeric: "tabular-nums",
  textAlign: "left",
  whiteSpace: "nowrap",
};

function parseWireReply(payloadJson: string): WireReply {
  return JSON.parse(payloadJson) as WireReply;
}

function formatNumber(n: number): string {
  return n.toLocaleString("en-US");
}

function formatCompactFloat(n: number): string {
  if (!Number.isFinite(n)) {
    return "0";
  }
  return n >= 100 ? n.toFixed(1) : n.toFixed(2);
}

export function App() {
  const stageRef = useRef<HTMLDivElement | null>(null);
  const handleRef = useRef<SpikeHostHandle | null>(null);
  const clientRef = useRef<PortGameClient | null>(null);

  const [stats, setStats] = useState<SpikeRenderStats>(INITIAL_STATS);
  const [transport, setTransport] = useState<ClientTransport>(() => detectClientTransport());
  const [summary, setSummary] = useState<WorldSummaryView | null>(null);
  const [provinces, setProvinces] = useState<ProvinceListView | null>(null);
  const [provinceOffset, setProvinceOffset] = useState<number>(0);
  const [statusMessage, setStatusMessage] = useState<string>("Connecting simulation host...");
  const [busy, setBusy] = useState<boolean>(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const fetchWorldViews = useCallback(async (client: PortGameClient, offset: number): Promise<void> => {
    const summaryReq: WireRequest = {
      kind: "view",
      view: { kind: "world_summary" },
      locale: "en",
    };
    const sumRes = await client.post({
      kind: "view",
      locale: "en",
      payloadJson: JSON.stringify(summaryReq),
    });
    if (!sumRes.ok) {
      setErrorMessage(sumRes.error.message);
      return;
    }
    const sumReply = parseWireReply(sumRes.payloadJson);
    if (sumReply.kind === "world_summary") {
      setSummary(sumReply);
    }

    const listReq: WireRequest = {
      kind: "view",
      view: { kind: "province_list", offset, limit: PROVINCE_PAGE_SIZE },
      locale: "en",
    };
    const listRes = await client.post({
      kind: "view",
      locale: "en",
      payloadJson: JSON.stringify(listReq),
    });
    if (!listRes.ok) {
      setErrorMessage(listRes.error.message);
      return;
    }
    const listReply = parseWireReply(listRes.payloadJson);
    if (listReply.kind === "province_list") {
      setProvinces(listReply);
      setProvinceOffset(listReply.offset);
    }
    setErrorMessage(null);
  }, []);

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

  useEffect(() => {
    let cancelled = false;
    let activeClient: PortGameClient | null = null;

    void createGameClient()
      .then(async (client) => {
        if (cancelled) {
          await client.dispose();
          return;
        }
        activeClient = client;
        clientRef.current = client;
        setTransport(client.transport);
        setStatusMessage(`Connected (${client.transport})`);
        await fetchWorldViews(client, 0);
      })
      .catch((err: unknown) => {
        if (!cancelled) {
          const message = err instanceof Error ? err.message : String(err);
          setErrorMessage(message);
          setStatusMessage("Connection failed");
        }
      });

    return () => {
      cancelled = true;
      clientRef.current = null;
      if (activeClient !== null) {
        void activeClient.dispose();
      }
    };
  }, [fetchWorldViews]);

  const handleImportY200 = async (): Promise<void> => {
    const client = clientRef.current;
    if (client === null || busy) {
      return;
    }
    setBusy(true);
    setErrorMessage(null);
    setStatusMessage("Fetching Y200 fixture...");
    try {
      const response = await fetch(Y200_FIXTURE_URL);
      if (!response.ok) {
        throw new Error(`HTTP ${response.status} loading ${Y200_FIXTURE_URL}`);
      }
      const jsonText = await response.text();
      setStatusMessage("Importing Y200 world into simulation host...");
      const req: WireRequest = {
        kind: "command",
        command: { kind: "import_godot_json", json: jsonText },
        locale: "en",
      };
      const res = await client.post(
        {
          kind: "command",
          locale: "en",
          payloadJson: JSON.stringify(req),
        },
        { timeoutMs: 60_000 },
      );
      if (!res.ok) {
        throw new Error(res.error.message);
      }
      const reply = parseWireReply(res.payloadJson);
      if (reply.kind === "world_summary") {
        setSummary(reply);
      }
      await fetchWorldViews(client, 0);
      setStatusMessage("Y200 world imported");
    } catch (err: unknown) {
      const message = err instanceof Error ? err.message : String(err);
      setErrorMessage(message);
      setStatusMessage("Import failed");
    } finally {
      setBusy(false);
    }
  };

  const handleCycleLens = async (): Promise<void> => {
    const client = clientRef.current;
    if (client === null || summary === null || busy) {
      return;
    }
    setBusy(true);
    setErrorMessage(null);
    try {
      const currentIdx = LENS_CYCLE.indexOf(
        summary.frontend.observer_map_lens as (typeof LENS_CYCLE)[number],
      );
      const nextLens = LENS_CYCLE[(currentIdx + 1) % LENS_CYCLE.length] ?? "sect_realms";
      const nextFrontend: FrontendBlock = {
        ...summary.frontend,
        observer_map_lens: nextLens,
      };
      const req: WireRequest = {
        kind: "command",
        command: { kind: "update_frontend", frontend: nextFrontend },
        locale: "en",
      };
      const res = await client.post({
        kind: "command",
        locale: "en",
        payloadJson: JSON.stringify(req),
      });
      if (!res.ok) {
        throw new Error(res.error.message);
      }
      await fetchWorldViews(client, provinceOffset);
      setStatusMessage(`Lens set to ${nextLens}`);
    } catch (err: unknown) {
      const message = err instanceof Error ? err.message : String(err);
      setErrorMessage(message);
    } finally {
      setBusy(false);
    }
  };

  const handlePageProvinces = async (delta: number): Promise<void> => {
    const client = clientRef.current;
    if (client === null || provinces === null || busy) {
      return;
    }
    const maxOffset = Math.max(0, provinces.total - PROVINCE_PAGE_SIZE);
    const nextOffset = Math.min(Math.max(0, provinceOffset + delta), maxOffset);
    if (nextOffset === provinceOffset) {
      return;
    }
    setBusy(true);
    try {
      const listReq: WireRequest = {
        kind: "view",
        view: { kind: "province_list", offset: nextOffset, limit: PROVINCE_PAGE_SIZE },
        locale: "en",
      };
      const res = await client.post({
        kind: "view",
        locale: "en",
        payloadJson: JSON.stringify(listReq),
      });
      if (!res.ok) {
        throw new Error(res.error.message);
      }
      const reply = parseWireReply(res.payloadJson);
      if (reply.kind === "province_list") {
        setProvinces(reply);
        setProvinceOffset(reply.offset);
      }
    } catch (err: unknown) {
      const message = err instanceof Error ? err.message : String(err);
      setErrorMessage(message);
    } finally {
      setBusy(false);
    }
  };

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

  const pageEnd = provinces !== null ? Math.min(provinces.offset + provinces.rows.length, provinces.total) : 0;

  return (
    <main className="ttd-shell" data-theme="rosewood">
      <div ref={stageRef} className="ttd-stage" data-testid="webgl-stage" />

      <header style={TOP_BAR_STYLE} aria-label="Wave 1 World Spine Telemetry">
        <div style={{ flex: "none", paddingRight: 4 }}>
          <div
            style={{
              fontFamily: "var(--ttd-font-heading)",
              fontSize: 16,
              fontWeight: 600,
              color: "var(--ttd-brass)",
              lineHeight: 1.1,
              whiteSpace: "nowrap",
            }}
          >
            Ten Thousand Daos
          </div>
          <div style={{ fontSize: 10, color: "var(--ttd-bone)", opacity: 0.78, whiteSpace: "nowrap" }} data-testid="hud-status">
            {statusMessage}
          </div>
        </div>

        <div style={STAT_CHIP_STYLE}>
          <span style={CHIP_LABEL_STYLE}>Transport</span>
          <span style={CHIP_VALUE_STYLE} data-testid="stat-transport">
            {transport}
          </span>
        </div>
        <div style={STAT_CHIP_STYLE}>
          <span style={CHIP_LABEL_STYLE}>Year / Season</span>
          <span style={CHIP_VALUE_STYLE} data-testid="stat-year-season">
            {summary !== null ? `Y${summary.year} · S${summary.season}` : "—"}
          </span>
        </div>
        <div style={STAT_CHIP_STYLE}>
          <span style={CHIP_LABEL_STYLE}>Living</span>
          <span style={CHIP_VALUE_STYLE} data-testid="stat-living">
            {summary !== null ? formatNumber(summary.living_count) : "—"}
          </span>
        </div>
        <div style={STAT_CHIP_STYLE}>
          <span style={CHIP_LABEL_STYLE}>Provinces</span>
          <span style={CHIP_VALUE_STYLE} data-testid="stat-provinces">
            {summary !== null ? formatNumber(summary.province_count) : "—"}
          </span>
        </div>
        <div style={STAT_CHIP_STYLE}>
          <span style={CHIP_LABEL_STYLE}>Sects</span>
          <span style={CHIP_VALUE_STYLE} data-testid="stat-sects">
            {summary !== null ? formatNumber(summary.sect_count) : "—"}
          </span>
        </div>
        <div style={STAT_CHIP_STYLE}>
          <span style={CHIP_LABEL_STYLE}>Ledger Gap</span>
          <span style={CHIP_VALUE_STYLE} data-testid="stat-ledger-gap">
            {summary !== null ? summary.money_ledger_gap.toExponential(2) : "—"}
          </span>
        </div>
        <div style={STAT_CHIP_STYLE}>
          <span style={CHIP_LABEL_STYLE}>Sim Hash</span>
          <span style={{ ...CHIP_VALUE_STYLE, fontSize: 11 }} data-testid="stat-sim-hash">
            {summary !== null ? summary.sim_hash : "—"}
          </span>
        </div>
        <div style={STAT_CHIP_STYLE}>
          <span style={CHIP_LABEL_STYLE}>Lens</span>
          <span style={CHIP_VALUE_STYLE} data-testid="stat-map-lens">
            {summary !== null ? summary.frontend.observer_map_lens : "—"}
          </span>
        </div>

        <div style={{ marginLeft: "auto", flex: "none", display: "flex", gap: 6 }}>
          <button
            type="button"
            className="ttd-btn"
            style={{ flex: "none", padding: "5px 9px", fontSize: 12, whiteSpace: "nowrap" }}
            disabled={busy || summary === null}
            onClick={() => void handleCycleLens()}
            data-testid="btn-cycle-lens"
          >
            Cycle Lens
          </button>
          <button
            type="button"
            className="ttd-btn ttd-btn-commit"
            style={{ flex: "none", padding: "5px 10px", fontSize: 12, whiteSpace: "nowrap" }}
            disabled={busy || clientRef.current === null}
            onClick={() => void handleImportY200()}
            data-testid="btn-import-y200"
          >
            {busy ? "Working..." : "Import Y200 World"}
          </button>
        </div>
      </header>

      {errorMessage !== null && (
        <div
          role="alert"
          data-testid="hud-error"
          style={{
            position: "absolute",
            top: 78,
            left: 12,
            maxWidth: 420,
            padding: "8px 12px",
            backgroundColor: "var(--ttd-cinnabar)",
            border: "1px solid var(--ttd-cinnabar-light)",
            borderRadius: 4,
            color: "var(--ttd-bone)",
            fontSize: 12,
            zIndex: 12,
          }}
        >
          {errorMessage}
        </div>
      )}

      <section style={PROVINCE_PANEL_STYLE} aria-label="Real World Provinces">
        <div
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            marginBottom: 6,
          }}
        >
          <h2
            style={{
              margin: 0,
              fontFamily: "var(--ttd-font-heading)",
              fontSize: 18,
              color: "var(--ttd-brass)",
            }}
          >
            Provinces (Live WorldDb)
          </h2>
          <span style={{ color: "var(--ttd-bone)", opacity: 0.78, fontVariantNumeric: "tabular-nums" }} data-testid="province-page-info">
            {provinces !== null && provinces.total > 0
              ? `${provinces.offset + 1}–${pageEnd} of ${provinces.total}`
              : "0 provinces"}
          </span>
        </div>

        <table style={{ width: "100%", borderCollapse: "collapse" }} data-testid="province-table">
          <thead>
            <tr style={{ color: "var(--ttd-brass)", borderBottom: "1px solid var(--ttd-brass)" }}>
              <th style={TABLE_CELL_STYLE}>ID</th>
              <th style={TABLE_CELL_STYLE}>Name</th>
              <th style={TABLE_CELL_STYLE}>Owner</th>
              <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>Pop</th>
              <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>Tax</th>
              <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>Qi</th>
            </tr>
          </thead>
          <tbody>
            {provinces !== null && provinces.rows.length > 0 ? (
              provinces.rows.map((row) => (
                <tr key={row.id}>
                  <td style={{ ...TABLE_CELL_STYLE, color: "var(--ttd-amber-wood)" }}>{row.id}</td>
                  <td
                    style={{
                      ...TABLE_CELL_STYLE,
                      maxWidth: 145,
                      overflow: "hidden",
                      textOverflow: "ellipsis",
                    }}
                    title={row.name}
                  >
                    {row.name}
                  </td>
                  <td
                    style={{
                      ...TABLE_CELL_STYLE,
                      maxWidth: 115,
                      overflow: "hidden",
                      textOverflow: "ellipsis",
                    }}
                    title={row.owner_sect_name ?? row.owner_sect_id ?? ""}
                  >
                    {row.owner_sect_name ?? row.owner_sect_id ?? "—"}
                  </td>
                  <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>
                    {formatCompactFloat(row.population)}
                  </td>
                  <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>
                    {formatCompactFloat(row.tax_base)}
                  </td>
                  <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>
                    {formatCompactFloat(row.qi)}
                  </td>
                </tr>
              ))
            ) : (
              <tr>
                <td
                  colSpan={6}
                  style={{ ...TABLE_CELL_STYLE, textAlign: "center", opacity: 0.72, padding: "12px 6px" }}
                >
                  Click “Import Y200 World” to load real provinces.
                </td>
              </tr>
            )}
          </tbody>
        </table>

        <div style={{ display: "flex", gap: 8, marginTop: 8 }}>
          <button
            type="button"
            className="ttd-btn"
            disabled={busy || provinces === null || provinceOffset <= 0}
            onClick={() => void handlePageProvinces(-PROVINCE_PAGE_SIZE)}
            data-testid="btn-prev-provinces"
          >
            Prev
          </button>
          <button
            type="button"
            className="ttd-btn"
            disabled={
              busy ||
              provinces === null ||
              provinceOffset + PROVINCE_PAGE_SIZE >= provinces.total
            }
            onClick={() => void handlePageProvinces(PROVINCE_PAGE_SIZE)}
            data-testid="btn-next-provinces"
          >
            Next
          </button>
        </div>
      </section>

      <section
        className="ttd-hud-card"
        style={{ top: "auto", bottom: 14, left: 12 }}
        aria-label="WebGLRenderer Spike S3"
      >
        <h2 className="ttd-hud-title">Dao Constellation · WebGL</h2>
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
