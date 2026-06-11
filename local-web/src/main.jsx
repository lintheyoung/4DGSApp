import React, { useMemo, useState } from "react";
import { createRoot } from "react-dom/client";
import { QueryClient, QueryClientProvider, useMutation, useQuery } from "@tanstack/react-query";
import {
  flexRender,
  getCoreRowModel,
  useReactTable,
} from "@tanstack/react-table";
import {
  Activity,
  CheckCircle2,
  Download,
  FolderOpen,
  Play,
  RefreshCw,
  Server,
  Upload,
  XCircle,
} from "lucide-react";
import "./styles.css";

const queryClient = new QueryClient();
const DEFAULT_WORKER_URL = "http://127.0.0.1:4317";

function api(workerUrl, path, options = {}) {
  return fetch(`${workerUrl}${path}`, options).then(async (response) => {
    const contentType = response.headers.get("content-type") || "";
    const body = contentType.includes("application/json") ? await response.json() : await response.text();
    if (!response.ok) {
      throw new Error(body?.error || body || `HTTP ${response.status}`);
    }
    return body;
  });
}

function formatNumber(value, digits = 3) {
  if (value === null || value === undefined || Number.isNaN(Number(value))) return "--";
  return Number(value).toFixed(digits);
}

function formatMs(value) {
  return `${formatNumber(value, 3)} ms`;
}

function App() {
  return (
    <QueryClientProvider client={queryClient}>
      <Workbench />
    </QueryClientProvider>
  );
}

function Workbench() {
  const [workerUrl, setWorkerUrl] = useState(DEFAULT_WORKER_URL);
  const [uploadId, setUploadId] = useState("");
  const [inputDir, setInputDir] = useState("");
  const [scan, setScan] = useState(null);
  const [activeJobId, setActiveJobId] = useState("");
  const [params, setParams] = useState({
    targetFps: 60,
    dropInitialSeconds: 0.2,
    timelineMode: "reference-camera",
    referenceCameraId: "",
    maxResidualMs: "",
    imageQuality: 2,
    outputName: "",
    makeZip: true,
  });

  const healthQuery = useQuery({
    queryKey: ["health", workerUrl],
    queryFn: () => api(workerUrl, "/health"),
    retry: false,
    refetchInterval: 5000,
  });

  const jobQuery = useQuery({
    queryKey: ["job", workerUrl, activeJobId],
    queryFn: () => api(workerUrl, `/jobs/${activeJobId}`),
    enabled: Boolean(activeJobId),
    refetchInterval: (query) => {
      const status = query.state.data?.status;
      return status === "queued" || status === "running" ? 1000 : false;
    },
  });

  const uploadMutation = useMutation({
    mutationFn: async (files) => {
      if (!files.length) throw new Error("Select at least two session ZIP files.");
      const upload = await api(workerUrl, "/uploads", { method: "POST" });
      for (const file of files) {
        await fetch(`${workerUrl}/uploads/${upload.uploadId}/${encodeURIComponent(file.name)}`, {
          method: "PUT",
          body: file,
        }).then(async (response) => {
          if (!response.ok) {
            const body = await response.json().catch(() => ({}));
            throw new Error(body.error || `Upload failed for ${file.name}`);
          }
        });
      }
      const nextScan = await api(workerUrl, "/scan", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ uploadId: upload.uploadId }),
      });
      return { upload, scan: nextScan };
    },
    onSuccess: ({ upload, scan: nextScan }) => {
      setUploadId(upload.uploadId);
      setScan(nextScan);
      setActiveJobId("");
      setParams((current) => ({
        ...current,
        referenceCameraId: nextScan.sessions?.[0]?.camera_id || "",
        outputName: `rigcapture_${upload.uploadId}`,
      }));
    },
  });

  const scanDirectoryMutation = useMutation({
    mutationFn: async () => api(workerUrl, "/scan", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ inputDir }),
    }),
    onSuccess: (nextScan) => {
      setUploadId("");
      setScan(nextScan);
      setActiveJobId("");
      setParams((current) => ({
        ...current,
        referenceCameraId: nextScan.sessions?.[0]?.camera_id || "",
        outputName: `rigcapture_${Date.now()}`,
      }));
    },
  });

  const jobMutation = useMutation({
    mutationFn: async () => {
      const request = {
        uploadId: uploadId || undefined,
        inputDir: uploadId ? undefined : inputDir || undefined,
        targetFps: Number(params.targetFps),
        dropInitialSeconds: Number(params.dropInitialSeconds),
        timelineMode: params.timelineMode,
        referenceCameraId: params.referenceCameraId || undefined,
        maxResidualMs: params.maxResidualMs === "" ? undefined : Number(params.maxResidualMs),
        imageQuality: Number(params.imageQuality),
        outputName: params.outputName || undefined,
        makeZip: Boolean(params.makeZip),
      };
      return api(workerUrl, "/jobs", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(request),
      });
    },
    onSuccess: (job) => {
      setActiveJobId(job.id);
    },
  });

  const workerOnline = healthQuery.status === "success";
  const currentJob = jobQuery.data;
  const busy = uploadMutation.isPending || scanDirectoryMutation.isPending || jobMutation.isPending;

  return (
    <main className="app-shell">
      <header className="topbar">
        <div>
          <h1>RigCapture Workbench</h1>
          <StatusPill online={workerOnline} status={healthQuery.status} />
        </div>
        <label className="worker-url">
          <span>Worker</span>
          <input value={workerUrl} onChange={(event) => setWorkerUrl(event.target.value)} />
        </label>
      </header>

      <section className="grid">
        <div className="panel">
          <SectionTitle icon={<Upload size={18} />} title="Input" />
          <label className="file-drop">
            <Upload size={26} />
            <strong>Session ZIPs</strong>
            <input
              type="file"
              multiple
              accept=".zip,application/zip"
              disabled={!workerOnline || busy}
              onChange={(event) => uploadMutation.mutate(Array.from(event.target.files || []))}
            />
          </label>

          <div className="inline-form">
            <label>
              <span>Local folder</span>
              <input value={inputDir} onChange={(event) => setInputDir(event.target.value)} placeholder="/path/to/session-zips" />
            </label>
            <button className="icon-button" disabled={!workerOnline || busy || !inputDir} onClick={() => scanDirectoryMutation.mutate()}>
              <FolderOpen size={18} />
              Scan
            </button>
          </div>

          <SectionTitle icon={<Activity size={18} />} title="Parameters" />
          <div className="parameter-grid">
            <label>
              <span>Target FPS</span>
              <select value={params.targetFps} onChange={(event) => setParams({ ...params, targetFps: Number(event.target.value) })}>
                <option value={30}>30</option>
                <option value={60}>60</option>
                <option value={120}>120</option>
              </select>
            </label>
            <label>
              <span>Drop start</span>
              <input type="number" step="0.05" min="0" value={params.dropInitialSeconds} onChange={(event) => setParams({ ...params, dropInitialSeconds: event.target.value })} />
            </label>
            <label>
              <span>Timeline</span>
              <select value={params.timelineMode} onChange={(event) => setParams({ ...params, timelineMode: event.target.value })}>
                <option value="reference-camera">Reference camera</option>
                <option value="target-grid">Target grid</option>
              </select>
            </label>
            <label>
              <span>Reference</span>
              <select value={params.referenceCameraId} onChange={(event) => setParams({ ...params, referenceCameraId: event.target.value })}>
                {(scan?.sessions || []).map((session) => (
                  <option key={session.camera_id} value={session.camera_id}>{session.camera_id}</option>
                ))}
              </select>
            </label>
            <label>
              <span>Max residual</span>
              <input placeholder="auto" value={params.maxResidualMs} onChange={(event) => setParams({ ...params, maxResidualMs: event.target.value })} />
            </label>
            <label>
              <span>JPEG q:v</span>
              <input type="number" min="1" max="31" value={params.imageQuality} onChange={(event) => setParams({ ...params, imageQuality: event.target.value })} />
            </label>
          </div>
          <label className="wide-label">
            <span>Output name</span>
            <input value={params.outputName} onChange={(event) => setParams({ ...params, outputName: event.target.value })} />
          </label>

          <button className="primary-button" disabled={!scan || !workerOnline || busy} onClick={() => jobMutation.mutate()}>
            <Play size={20} />
            Start Processing
          </button>

          <Messages errors={[uploadMutation.error, scanDirectoryMutation.error, jobMutation.error, healthQuery.error]} />
        </div>

        <div className="panel">
          <SectionTitle icon={<Server size={18} />} title="Sessions" />
          <SessionTable sessions={scan?.sessions || []} />
          <SectionTitle icon={<RefreshCw size={18} />} title="Job" />
          <JobPanel workerUrl={workerUrl} job={currentJob} />
        </div>
      </section>
    </main>
  );
}

function StatusPill({ online, status }) {
  if (online) {
    return <div className="status ok"><CheckCircle2 size={18} />Local worker online</div>;
  }
  return <div className="status bad"><XCircle size={18} />Worker offline · npx rigcapture-local-worker</div>;
}

function SectionTitle({ icon, title }) {
  return (
    <div className="section-title">
      {icon}
      <h2>{title}</h2>
    </div>
  );
}

function Messages({ errors }) {
  const active = errors.filter(Boolean);
  if (!active.length) return null;
  return (
    <div className="messages">
      {active.map((error, index) => (
        <div key={index}>{error.message || String(error)}</div>
      ))}
    </div>
  );
}

function SessionTable({ sessions }) {
  const columns = useMemo(() => [
    { header: "Camera", accessorKey: "camera_id" },
    { header: "Frames", accessorKey: "source_frame_count" },
    { header: "FPS", cell: ({ row }) => formatNumber(row.original.actual_fps_estimate, 3) },
    { header: "Format", cell: ({ row }) => {
      const format = row.original.selected_format;
      return format ? `${format.width}x${format.height} @ ${format.target_fps}` : "--";
    } },
    { header: "Dropped", cell: ({ row }) => row.original.recording_stats?.dropped_frame_estimate ?? "--" },
    { header: "Sync", cell: ({ row }) => row.original.sync?.status || "--" },
  ], []);
  const table = useReactTable({ data: sessions, columns, getCoreRowModel: getCoreRowModel() });
  if (!sessions.length) {
    return <div className="empty">No sessions scanned.</div>;
  }
  return (
    <div className="table-wrap">
      <table>
        <thead>
          {table.getHeaderGroups().map((headerGroup) => (
            <tr key={headerGroup.id}>
              {headerGroup.headers.map((header) => (
                <th key={header.id}>{flexRender(header.column.columnDef.header, header.getContext())}</th>
              ))}
            </tr>
          ))}
        </thead>
        <tbody>
          {table.getRowModel().rows.map((row) => (
            <tr key={row.id}>
              {row.getVisibleCells().map((cell) => (
                <td key={cell.id}>{flexRender(cell.column.columnDef.cell, cell.getContext())}</td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

function JobPanel({ workerUrl, job }) {
  if (!job) {
    return <div className="empty">No active job.</div>;
  }
  const summary = job.manifest?.timing_summary;
  return (
    <div className="job-panel">
      <div className={`job-status ${job.status}`}>{job.status}</div>
      {summary ? (
        <div className="metrics">
          <Metric label="Pairs" value={summary.pair_count} />
          <Metric label="Delta p95" value={formatMs(summary.pair_delta_ms?.p95_abs)} />
          <Metric label="Delta max" value={formatMs(summary.pair_delta_ms?.max_abs)} />
          <Metric label="Residual p95" value={formatMs(summary.max_abs_residual_ms?.p95)} />
        </div>
      ) : null}
      {job.manifest?.zip_path ? (
        <a className="download-button" href={`${workerUrl}/jobs/${job.id}/download`}>
          <Download size={18} />
          Download ZIP
        </a>
      ) : null}
      {job.manifest?.output_dir ? <code className="path-code">{job.manifest.output_dir}</code> : null}
      {job.error ? <div className="messages"><div>{job.error}</div></div> : null}
      <div className="log-box">
        {(job.logs || []).map((entry, index) => (
          <div key={index}><span>{new Date(entry.at).toLocaleTimeString()}</span>{entry.message}</div>
        ))}
      </div>
    </div>
  );
}

function Metric({ label, value }) {
  return (
    <div className="metric">
      <span>{label}</span>
      <strong>{value}</strong>
    </div>
  );
}

createRoot(document.getElementById("root")).render(<App />);
