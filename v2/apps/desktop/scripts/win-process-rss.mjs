/* global process */
/**
 * Windows process-tree WorkingSet/PeakWorkingSet64/PrivateMemorySize64 (commit charge) sampler
 * extracted from `measure_desktop_rss.mjs`.
 *
 * Uses `Get-Process` (`PeakWorkingSet64` in bytes) per PID with WMI
 * `PeakWorkingSetSize * 1024` (KiB -> bytes!) fallback so peak RSS is never
 * under-reported by 1,024x (`RC06-P1-09`).
 */
import { spawnSync } from "node:child_process";

export function measureProcessTreeWorkingSet(rootPid) {
  if (process.platform === "win32") {
    const ps = `
      $root = ${Number(rootPid)}
      $all = Get-CimInstance Win32_Process | Select-Object ProcessId,ParentProcessId,Name,CommandLine,WorkingSetSize,PeakWorkingSetSize,PrivatePageCount
      $seen = @{}
      $queue = New-Object System.Collections.Queue
      $queue.Enqueue([int]$root)
      $seen[[int]$root] = $true
      while ($queue.Count -gt 0) {
        $cur = [int]$queue.Dequeue()
        foreach ($p in $all) {
          if ([int]$p.ParentProcessId -eq $cur -and -not $seen.ContainsKey([int]$p.ProcessId)) {
            $seen[[int]$p.ProcessId] = $true
            $queue.Enqueue([int]$p.ProcessId)
          }
        }
      }
      $rows = @()
      foreach ($p in $all) {
        if ($seen.ContainsKey([int]$p.ProcessId)) {
          $role = "main"
          $cmd = [string]$p.CommandLine
          if ($cmd -match '--type=gpu-process') { $role = "gpu-process" }
          elseif ($cmd -match '--type=renderer') { $role = "renderer" }
          elseif ($cmd -match '--utility-sub-type=node\\.mojom\\.NodeService' -or $cmd -match 'ttd-sim') { $role = "utility-sim" }
          elseif ($cmd -match '--type=utility') { $role = "utility" }
          elseif ($cmd -match '--type=crashpad-handler') { $role = "crashpad" }
          elseif ([int]$p.ProcessId -ne $root) { $role = "child" }
          $gp = Get-Process -Id $p.ProcessId -ErrorAction SilentlyContinue
          if ($null -ne $gp) {
            $wsBytes = [int64]$gp.WorkingSet64
            $peakBytes = [int64]$gp.PeakWorkingSet64
            $privBytes = [int64]$gp.PrivateMemorySize64
          } else {
            $wsBytes = [int64]$p.WorkingSetSize
            $peakBytes = ([int64]$p.PeakWorkingSetSize) * 1024
            $privBytes = [int64]$p.PrivatePageCount
          }
          $rows += [PSCustomObject]@{
            pid = [int]$p.ProcessId; ppid = [int]$p.ParentProcessId; name = [string]$p.Name; role = $role
            wsBytes = $wsBytes; peakWsBytes = $peakBytes; privateCommitBytes = $privBytes
          }
        }
      }
      $rows | ConvertTo-Json -Compress
    `;
    const res = spawnSync("powershell", ["-NoProfile", "-Command", ps], {
      encoding: "utf8",
      timeout: 15000,
    });
    if (res.status !== 0 || !res.stdout.trim()) {
      throw new Error(`PowerShell process tree measurement failed: ${res.stderr || res.status}`);
    }
    const parsed = JSON.parse(res.stdout.trim());
    const rows = Array.isArray(parsed) ? parsed : [parsed];
    const mapped = rows.map((r) => {
      const wsBytes = Number(r.wsBytes || 0);
      const peakWsBytes = Number(r.peakWsBytes || 0);
      const privateCommitBytes = Number(r.privateCommitBytes || 0);
      if (peakWsBytes > 0 && peakWsBytes + 65536 < wsBytes) {
        throw new Error(
          `Process-tree RSS unit sanity violation for pid=${r.pid}: peakWsBytes=${peakWsBytes} < wsBytes=${wsBytes}`,
        );
      }
      return {
        pid: r.pid,
        ppid: r.ppid,
        name: r.name,
        role: r.role,
        rssMiB: Number((wsBytes / (1024 * 1024)).toFixed(2)),
        peakWsMiB: Number((Math.max(peakWsBytes, wsBytes) / (1024 * 1024)).toFixed(2)),
        privateCommitMiB: Number((privateCommitBytes / (1024 * 1024)).toFixed(2)),
      };
    });
    const totalBytes = rows.reduce((sum, r) => sum + Number(r.wsBytes || 0), 0);
    const totalPeakBytes = rows.reduce(
      (sum, r) => sum + Math.max(Number(r.peakWsBytes || 0), Number(r.wsBytes || 0)),
      0,
    );
    const totalPrivateCommitBytes = rows.reduce((sum, r) => sum + Number(r.privateCommitBytes || 0), 0);
    const totalMiB = Number((totalBytes / (1024 * 1024)).toFixed(2));
    const peakWorkingSetTotalMiB = Number((totalPeakBytes / (1024 * 1024)).toFixed(2));
    const privateCommitTotalMiB = Number((totalPrivateCommitBytes / (1024 * 1024)).toFixed(2));
    if (peakWorkingSetTotalMiB + 0.5 < totalMiB) {
      throw new Error(
        `Process-tree RSS unit sanity violation: peakWorkingSetTotalMiB=${peakWorkingSetTotalMiB} < totalMiB=${totalMiB}`,
      );
    }
    return {
      rows: mapped,
      totalMiB,
      peakWorkingSetTotalMiB,
      privateCommitTotalMiB,
    };
  }
  throw new Error(`Unsupported platform for RSS harness: ${process.platform}`);
}
