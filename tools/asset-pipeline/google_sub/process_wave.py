"""Install a completed (or partial-on-429) image-generator wave cleanly.

Steps:
1. Merge worker map JSONs into a combined batch-map JSON (filtering out null/missing paths).
2. Run slice_install.py --batch-map <merged> --category <cat>.
3. Run make_qc_sheet.py --category <cat> --ids <ids> BEFORE refreshing manifests.
4. Refresh missing manifests & batches (manifest_missing.py --no-collages + make_batches.py).
5. Run Godot --headless --import, flip any new assets/icons/**/*.png.import
   mipmaps/generate=false -> true, and re-run --import once if any were flipped.

Usage (worktree root):
  python -I tools/asset-pipeline/google_sub/process_wave.py --category techniques --tag waveD2a_techniques --maps map1.json map2.json --merged-out merged.json
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import subprocess
import sys

WT_ROOT = Path(__file__).resolve().parents[3]
DEFAULT_GODOT = r"C:\Godot\Godot_v4.7.1-stable_win64_console.exe"


def run_step(cmd: list[str], cwd: Path) -> None:
    """Run a child process in cwd and exit immediately on non-zero returncode."""
    print(f"$ {' '.join(cmd)}", flush=True)
    res = subprocess.run(cmd, cwd=str(cwd), check=False)
    if res.returncode != 0:
        raise SystemExit(res.returncode)


def flip_icon_mipmaps(wt_root: Path | None = None) -> int:
    """Enable mipmaps/generate=true on newly imported PNG icons under assets/icons."""
    root = wt_root or WT_ROOT
    flipped = 0
    for p in sorted((root / "assets" / "icons").rglob("*.png.import")):
        raw = p.read_bytes()
        if b"mipmaps/generate=false" not in raw:
            continue
        eol = b"\r\n" if b"\r\n" in raw else b"\n"
        lines = raw.decode("utf-8").splitlines()
        new_lines = ["mipmaps/generate=true" if l == "mipmaps/generate=false" else l for l in lines]
        trailing = eol if raw.endswith(b"\n") else b""
        p.write_bytes(eol.join(l.encode("utf-8") for l in new_lines) + trailing)
        flipped += 1
    return flipped


def main() -> int:
    """Merge wave outputs, install icons, build QC sheet, refresh batches, and run Godot import."""
    ap = argparse.ArgumentParser(description="Merge, slice/install, QC, refresh batches, and Godot-import a wave.")
    ap.add_argument("--category", required=True, help="Asset category (effects, techniques, arts, named_items, etc.).")
    ap.add_argument("--tag", required=True, help="Tag for qc_<tag>.png output under tools/asset-pipeline/google_sub/qc/.")
    ap.add_argument("--maps", nargs="+", required=True, help="One or more worker output map JSON files.")
    ap.add_argument("--merged-out", required=True, help="Destination path for merged batch-map JSON.")
    ap.add_argument("--godot", default=DEFAULT_GODOT, help="Path to Godot console executable.")
    args = ap.parse_args()

    merged: dict[str, dict] = {}
    for mp in args.maps:
        data = json.loads(Path(mp).read_text(encoding="utf-8"))
        for k, v in data.items():
            if str(k).startswith("_"):
                continue
            if not isinstance(v, dict):
                continue
            img = v.get("image_path") or v.get("image")
            if not img or not Path(img).exists():
                continue
            merged[str(k)] = v

    if not merged:
        print("NO_IMAGES_TO_INSTALL")
        return 0

    merged_path = Path(args.merged_out)
    merged_path.parent.mkdir(parents=True, exist_ok=True)
    merged_path.write_text(json.dumps(merged, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Merged {len(merged)} items -> {merged_path}")

    gs = WT_ROOT / "tools" / "asset-pipeline" / "google_sub"
    run_step([sys.executable, "-I", str(gs / "slice_install.py"), "--batch-map", str(merged_path), "--category", args.category], WT_ROOT)

    ids_csv = ",".join(merged.keys())
    qc_out = gs / "qc" / f"qc_{args.tag}.png"
    run_step(
        [sys.executable, "-I", str(gs / "make_qc_sheet.py"), "--category", args.category, "--ids", ids_csv, "--out", str(qc_out)],
        WT_ROOT,
    )

    run_step([sys.executable, "-I", str(gs / "manifest_missing.py"), "--no-collages"], WT_ROOT)
    run_step([sys.executable, "-I", str(gs / "make_batches.py")], WT_ROOT)
    run_step([args.godot, "--headless", "--path", str(WT_ROOT), "--import"], WT_ROOT)

    flipped = flip_icon_mipmaps(WT_ROOT)
    print(f"Flipped mipmaps/generate=true on {flipped} new .png.import file(s)")
    if flipped > 0:
        run_step([args.godot, "--headless", "--path", str(WT_ROOT), "--import"], WT_ROOT)

    idx = json.loads((gs / "batches" / "index.json").read_text(encoding="utf-8"))
    print("=== Remaining Batches Summary ===")
    for cat in ("effects", "techniques", "arts", "named_items"):
        c = idx["categories"][cat]
        bids = [b["batch_id"] for b in c["batches"][:4]]
        print(f"  {cat}: {c['remaining_items']} items / {c['batch_count']} batches (next: {bids})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
