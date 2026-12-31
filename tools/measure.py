"""Compare source and baked projects without modifying the checkout. Python 3.9+."""
import argparse
import json
from pathlib import Path
import shutil
import statistics
import subprocess
import tempfile

import windows


def measure(godot, folder):
    proc = subprocess.run([godot, "--headless", "--max-fps", "0", "-s", "tools/bench.gd", "--", "--layers"],
                          cwd=folder, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                          encoding="utf8", timeout=60)
    records = [line[6:] for line in proc.stdout.splitlines() if line.startswith("BENCH ")]
    if proc.returncode or "ERROR:" in proc.stdout or "leaked at exit" in proc.stdout or len(records) != 1:
        raise RuntimeError(proc.stdout[-1800:])
    data = json.loads(records[0])
    if data["warm"][0] != data["end"][0] or data["layers"]["textures"] != 2:
        raise RuntimeError("Unexpected node growth or extra texture")
    return {
        "start_ms": data["start_ms"], "create_ms": data["create_ms"], "train_ms": data["cold_ms"][1],
        "cut_tick_p95_ms": data["cut_tick_p95_ms"],
        "cut_p50_ms": data["cut_p50_ms"], "cut_p95_ms": data["cut_p95_ms"],
        "peak_bytes": data["peak_bytes"], "nodes": data["end"][0],
        "layers_p50_ms": data["layers"]["p50_ms"], "layers_p95_ms": data["layers"]["p95_ms"],
        "layers_peak_bytes": data["layers"]["peak_bytes"], "layers_children": data["layers"]["children"]}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--runs", type=int, default=5)
    parser.add_argument("--godot", default="godot")
    args = parser.parse_args()
    godot = shutil.which(args.godot)
    if not godot or args.runs < 1:
        parser.error("Provide Godot and a positive run count")
    print(subprocess.check_output([godot, "--version"], text=True).strip(), flush=True)
    with tempfile.TemporaryDirectory() as temp:
        sources = Path(temp)/"source"
        prepared = Path(temp)/"prepared"
        windows.stage(sources)
        shutil.copyfile(windows.ROOT/"tools/bench.gd", sources/"tools/bench.gd")
        shutil.copytree(sources, prepared)
        windows.run([godot, "--headless", "-s", "tools/bake.gd"], prepared, "Verified all built-in art and sound.")
        results = {"source": [], "prepared": []}
        for i in range(args.runs):
            order = [sources, prepared] if i % 2 == 0 else [prepared, sources]
            for folder in order:
                row = measure(godot, folder)
                print(folder.name, i+1, json.dumps(row), flush=True)
                results[folder.name].append(row)
        for key, rows in results.items():
            summary = {k: statistics.median(row[k] for row in rows) for k in rows[0]}
            print("MEDIAN", key, json.dumps(summary))


if __name__ == "__main__":
    main()
